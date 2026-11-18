extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	_test_charges_and_reserve()
	_test_complete_identity()
	await _test_recycling_mouse()
	if _failures == 0:
		print("PASS: три переработки и резерв (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_charges_and_reserve() -> void:
	var f := _ready_fixture()
	var recycling: RecyclingService = f.model.recycling
	_expect(recycling.charges == 3 and recycling.portion == 100.0, "Начальные заряды/порция")
	_expect(not recycling.recycle() and recycling.charges == 3, "Пустая лопатка потратила заряд")
	for index: int in range(3):
		var ingredient: StringName = &"basic_sauce" if index == 1 else &"chicken"
		_expect(f.model.spill(StringName("paid:%d" % index), ingredient, Vector3.ZERO, 0.003) > 0.0, "Маленькое оплаченное пятно не создано")
		f.model.dirt.collect(Vector3.ZERO, 100.0)
		var expenses: float = f.economy.expenses
		_expect(recycling.recycle() and not f.model.dirt.has_residue, "Переработка не освободила лопатку")
		_expect(recycling.charges == 2 - index and f.inventory.recovered_amount == (index + 1) * 100.0, "Не одна порция за заряд")
		_expect(not recycling.recycle() and f.economy.expenses == expenses, "Повтор переработки/возврат расходов")
	f.model.spill(&"fourth", &"chicken", Vector3.ZERO, 0.003)
	f.model.dirt.collect(Vector3.ZERO, 100.0)
	_expect(not recycling.recycle() and f.inventory.recovered_amount == 300.0 and f.model.dirt.held_amount > 0.0, "Четвёртая переработка прошла/потеряла остатки")
	f.model.dirt.dump_to_trash()
	var expenses: float = f.economy.expenses
	_near(f.model.apply_ingredient(&"use:reserve", &"board_1", &"mystery_filling", Vector2.ONE * 0.5, 8.4), 280.0, "Резерв не наносится на блюдо")
	_near(f.economy.expenses, expenses, "Резерв повторно оплачен")
	_near(f.inventory.recovered_amount, 20.0, "Резерв не списан первым")
	f.model.apply_ingredient(&"use:mixed", &"board_1", &"mystery_filling", Vector2.ONE * 0.5, 1.2)
	_near(f.inventory.recovered_amount, 0.0, "Резерв ушёл ниже нуля")
	_near(f.economy.expenses - expenses, 3.0, "Смешанный расход не оплатил только 20 единиц")
	f.model.apply_ingredient(&"use:paid", &"board_1", &"mystery_filling", Vector2.ONE * 0.5, 3.0)
	_near(f.economy.expenses - expenses, 18.0, "Платный источник недоступен при нуле зарядов")
	_near(f.model.draft(&"board_1").actual[&"mystery_filling"], 420.0, "Резерв потерял ID/состав")
	f.model.apply_ingredient(&"use:paid", &"board_1", &"mystery_filling", Vector2.ONE * 0.5, 3.0)
	_near(f.model.draft(&"board_1").actual[&"mystery_filling"], 420.0, "Повтор нанёс вторую порцию")


func _test_complete_identity() -> void:
	var f := _ready_fixture()
	var dirt: SurfaceDirt = f.model.dirt
	# Оплаченная фикстура связного участка: три клетки и мост.
	f.inventory.consume(&"fixture:paid", &"chicken", 9.0)
	for x: float in [0.01, 0.09, 0.17]:
		dirt.deposit(&"chicken", 3.0, Vector3(x, 0, 0))
	dirt.collect(Vector3(0.09, 0, 0), 3.0)
	_expect(not f.model.recycling.recycle() and f.model.recycling.charges == 3, "Разделение позволило переработать неполную кучку")
	dirt.collect(Vector3(0.01, 0, 0), 3.0)
	dirt.dump_to_trash()
	dirt.collect(Vector3(0.17, 0, 0), 3.0)
	_expect(not f.model.recycling.recycle() and f.inventory.recovered_amount == 0.0, "Выброшенная часть позволила награду за остаток")
	dirt.dump_to_trash()
	# Новая грязь после уборки — новая идентичность, не повтор прошлой.
	f.model.spill(&"fresh", &"basic_sauce", Vector3.ZERO, 0.03)
	dirt.collect(Vector3.ZERO, 99.0)
	_expect(f.model.recycling.recycle() and f.inventory.recovered_amount == 100.0, "Новая соусная кучка не переработана")
	_expect(not f.model.recycling.recycle(), "Один ID переработан дважды")
	# Целый лист и удалённая с него начинка не попадают в SurfaceDirt.
	f.model.apply_meat(&"sheet:meat", &"board_1", Vector2.ONE * 0.5, 0.3)
	f.model.remove_filling(&"board_1", Vector2.ONE * 0.5, 10.0)
	_expect(not f.model.recycling.recycle() and f.model.recycling.charges == 2, "Излишки с лаваша переработаны")
	var merged := SurfaceDirt.new()
	merged.deposit(&"chicken", 1.0, Vector3(0.01, 0, 0))
	merged.deposit(&"chicken", 1.0, Vector3(0.17, 0, 0))
	merged.deposit(&"basic_sauce", 1.0, Vector3(0.09, 0, 0))
	for x: float in [0.01, 0.09, 0.17]:
		merged.collect(Vector3(x, 0, 0), 99.0)
	var service := RecyclingService.new(merged, f.inventory, _catalog)
	_expect(service.recycle() and service.charges == 2 and not service.recycle(), "Объединённая кучка дала больше одной порции")


func _test_recycling_mouse() -> void:
	await _open_working_scene()
	var point: Vector2 = _board_point(Vector2(1.06, 0.5))
	_send_button(point, true)
	_shift.session.advance(0.3)
	_send_button(point, false)
	var dirt: SurfaceDirt = _shift.preparation.model.dirt
	_expect(dirt.has_residue, "Нет оплаченного пятна")
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/Spatula"))
	_send_button(point, true)
	_shift.session.advance(1.0)
	_send_button(point, false)
	_expect(dirt.held_amount > 0.0, "Мышь не собрала кучку")
	_shift._camera_rig.select_view(&"cleaning")
	await process_frame
	await process_frame
	await _click_area(&"mystery_filling")
	_expect(not dirt.has_residue and _shift.inventory.recovered_amount == 100.0 and _shift.preparation.model.recycling.charges == 2, "Контейнер не переработал собранное")
	await _click_area(&"mystery_filling")
	_expect(_shift.inventory.recovered_amount == 100.0, "Повторный клик добавил резерв")
	_shift._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	point = _board_point(Vector2.ONE * 0.5)
	_send_button(point, true)
	_shift.session.advance(3.0)
	_send_button(point, false)
	_expect(_shift.inventory.recovered_amount == 0.0 and _shift.economy.expenses == 11.5, "Реальное нанесение резерва оплачено повторно")
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Новая смена не открылась")
	await _settle()
	_shift = current_scene as ShiftController
	_expect(_shift.preparation.model.recycling.charges == 3 and _shift.inventory.recovered_amount == 0.0, "Новая смена унаследовала заряды/резерв")
