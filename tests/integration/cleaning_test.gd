extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	_test_collection()
	_test_identity()
	await _test_mouse_cleaning()
	if _failures == 0:
		print("PASS: уборка лопаткой и мусор (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_collection() -> void:
	var f := _ready_fixture()
	var dirt: SurfaceDirt = f.model.dirt
	# Два участка для проверки частичного сбора.
	f.inventory.consume(&"patch:meat", &"chicken", 12.0)
	f.inventory.consume(&"patch:sauce", &"basic_sauce", 8.0)
	dirt.deposit(&"chicken", 12.0, Vector3.ZERO)
	dirt.deposit(&"basic_sauce", 8.0, Vector3(1, 0, 0))
	var expenses: float = f.economy.expenses
	var stock: Dictionary = f.inventory.stock(&"chicken")
	for amount: float in [0.0, -1.0, NAN, INF]:
		_near(dirt.collect(Vector3.ZERO, amount), 0.0, "Недопустимое количество собрано")
	_near(dirt.collect(Vector3(NAN, 0, 0), 1.0), 0.0, "Невалидная позиция принята")
	_near(dirt.collect(Vector3(5, 0, 0), 1.0), 0.0, "Собрано удалённое пятно")
	_near(dirt.collect(Vector3.ZERO, 5.0), 5.0, "Частичный сбор")
	_expect(dirt.has_residue and dirt.snapshot().size() == 2 and dirt.held_amount == 5.0, "Частичный сбор очистил весь стол")
	_near(dirt.collect(Vector3(1, 0, 0), 99.0), 0.0, "Лопатка смешала разные кучки")
	_expect(dirt.last_error == "Сначала выгрузите лопатку в мусор", "Нет подсказки про вторую кучку")
	_near(dirt.collect(Vector3.ZERO, 99.0), 7.0, "Сбор превысил остаток")
	_expect(dirt.dump_to_trash() and dirt.has_residue and dirt.held_amount == 0.0, "Выгрузка одной кучки очистила другие остатки")
	_expect(not dirt.dump_to_trash(), "Повторная выгрузка успешна")
	_near(dirt.collect(Vector3(1, 50, 0), 99.0), 8.0, "Соус не собран в плоскости стола")
	_expect(dirt.snapshot().is_empty() and dirt.has_residue, "Остатки на лопатке не учитываются")
	var held: Dictionary = dirt.held_snapshot()
	held.amounts.clear()
	_expect(dirt.held_snapshot().amounts[&"basic_sauce"] == 8.0, "Снимок изменил лопатку")
	_expect(dirt.dump_to_trash() and not dirt.has_residue, "После полной уборки остались следы")
	_expect(f.economy.expenses == expenses and f.inventory.stock(&"chicken") == stock, "Уборка вернула оплату/изменяла запас")
	_expect(f.model.apply_meat(&"after:clean", &"board_1", Vector2.ONE * 0.5, 0.3) > 0.0, "Нанесение после уборки недоступно")
	f.orders.bind_board(&"2", &"board_2")
	_expect(f.model.place_lavash(&"board_2", &"plain_lavash"), "Нельзя положить лаваш после уборки")


func _test_identity() -> void:
	var dirt := SurfaceDirt.new()
	var left := Vector3(0.01, 1, 0.01)
	var right := Vector3(0.17, 1, 0.01)
	var bridge := Vector3(0.09, 1, 0.01)
	dirt.deposit(&"chicken", 3.0, left)
	dirt.deposit(&"basic_sauce", 3.0, right)
	_expect(dirt.snapshot()[Vector3i.ZERO].pile_id != dirt.snapshot()[Vector3i(2, 0, 0)].pile_id, "Раздельные участки имеют общий ID")
	dirt.deposit(&"carrot", 3.0, bridge)
	var pile: int = dirt.snapshot()[Vector3i.ZERO].pile_id
	_expect(dirt.snapshot()[Vector3i(2, 0, 0)].pile_id == pile, "Мост не объединил соседей")
	dirt.collect(bridge, 3.0)
	_expect(dirt.snapshot().size() == 2 and dirt.snapshot()[Vector3i(2, 0, 0)].pile_id == pile, "Разделение создало новую кучку")
	dirt.collect(left, 99.0)
	dirt.collect(right, 99.0)
	_near(dirt.held_amount, 9.0, "Масса потеряна при слиянии/разделении")
	_expect(dirt.held_snapshot().amounts.size() == 3, "Состав смеси потерян")
	dirt.dump_to_trash()
	dirt.deposit(&"chicken", 2.0, left)
	_expect(dirt.snapshot()[Vector3i.ZERO].pile_id != pile, "Новая грязь повторно использовала ID")
	dirt.deposit(&"chicken", 2.0, Vector3(0.09, 1, 0.09))
	_expect(dirt.snapshot()[Vector3i(1, 0, 1)].pile_id != dirt.snapshot()[Vector3i.ZERO].pile_id, "Диагональ считается общей стороной")
	# Смесь в одной клетке собирается пропорционально без потери соуса.
	var mixed := SurfaceDirt.new()
	mixed.deposit(&"chicken", 6.0, left)
	mixed.deposit(&"basic_sauce", 2.0, left)
	mixed.collect(left, 4.0)
	_near(mixed.held_snapshot().amounts[&"chicken"], 3.0, "Пропорция мяса")
	_near(mixed.held_snapshot().amounts[&"basic_sauce"], 1.0, "Пропорция соуса")
	_near(mixed.snapshot()[Vector3i.ZERO].amounts[&"basic_sauce"], 1.0, "Остаток соуса")
	var stacked := SurfaceDirt.new()
	stacked.deposit(&"chicken", 2.0, left)
	stacked.deposit(&"basic_sauce", 5.0, left + Vector3.UP * 0.1, SurfaceDirt.Surface.BOARD_1)
	_expect(stacked.snapshot().size() == 2, "Доска и столешница разделяют одну клетку")
	_near(stacked.collect(left, 9.0, SurfaceDirt.Surface.BOARD_1), 5.0, "Лопатка задела другую поверхность")
	_expect(stacked.recyclable_pile() >= 0 and stacked.snapshot().size() == 1, "Разные поверхности объединены в одну лужу")


func _test_mouse_cleaning() -> void:
	await _open_working_scene()
	var point: Vector2 = _board_point(Vector2(1.06, 0.5))
	_send_button(point, true)
	_shift.session.advance(0.3)
	_send_button(point, false)
	var dirt: SurfaceDirt = _shift.preparation.model.dirt
	_expect(dirt.has_residue and dirt.snapshot().size() == 1, "Мышь мимо листа не оставила грязь")
	if dirt.snapshot().is_empty():
		return
	var spill: Vector3 = dirt.snapshot().values()[0].position
	# Добавляем отдельный оплаченный пролив на столешнице для проверки обеих высот.
	var second := Vector3(0, 1.031, 1.1)
	_shift.preparation.model.spill(&"test:second-patch", &"carrot", second, 0.6)
	_shift.surface.refresh()
	_shift.preparation.refresh()
	_expect(_shift.get_node("World/SurfaceDirt").get_child_count() == 2, "Грязь не отображена")
	_test_puddle_geometry(spill, second)
	var filling: Vector2 = _board_point(Vector2(0.5, 0.5))
	_send_button(filling, true)
	_shift.session.advance(0.3)
	_send_button(filling, false)
	_near(_mass(), 10.0, "Мышь не продолжила нанесение при наличии луж")
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/Spatula"))
	_send_button(filling, true)
	_motion(_board_point(Vector2(0.7, 0.5)))
	_shift.session.advance(0.1)
	_send_button(filling, false)
	_expect(_shift.preparation.model.draft(&"board_1").occupied_cells == 2 and dirt.held_amount == 0.0, "Лужи перехватили жест правки начинки")
	await _capture_cleaning("dirty")
	var expenses: float = _shift.economy.expenses
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/Spatula"))
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	point = camera.unproject_position(spill)
	_send_button(point, true)
	_shift.session.advance(0.05)
	_expect(dirt.held_amount > 0.0 and not dirt.snapshot().is_empty(), "Удержание не собрало часть грязи")
	var before: float = dirt.held_amount
	_motion(Vector2(1050, 180))
	_shift.session.advance(0.2)
	_near(dirt.held_amount, before, "Движение над UI продолжило уборку")
	_motion(point)
	_shift.session.pause()
	_shift.session.advance(100.0)
	_shift.session.resume()
	_shift.session.advance(0.2)
	_near(dirt.held_amount, before, "Пауза/продолжение возобновили старую уборку")
	_send_button(point, true)
	_shift.session.advance(1.0)
	_send_button(point, false)
	_expect(dirt.snapshot().size() == 1 and dirt.has_residue, "Уборка первой кучки удалила вторую")
	_expect(_shift.get_node("World/SurfaceDirt").get_child_count() == 1, "Число пятен после сбора неверно")
	_expect((_shift.get_node("Overlay/PreparationStatus/Tools/Readout") as Label).text.contains("На лопатке:"), "Нет подсказки о выгрузке")
	await _capture_cleaning("spatula")
	_shift._camera_rig.select_view(&"cleaning")
	await process_frame
	await process_frame
	var trash: Node3D = _shift.get_node("World/Kitchen/Stations/Trash")
	point = camera.unproject_position(trash.global_position)
	_send_button(point, true)
	_send_button(point, false)
	_expect(_shift.interaction.selected_station_id == &"trash" and dirt.held_amount == 0.0 and dirt.has_residue, "Первая выгрузка убрала вторую кучку")
	_shift._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	point = camera.unproject_position(second)
	_send_button(point, true)
	_shift.session.advance(1.0)
	_send_button(point, false)
	_expect(dirt.snapshot().is_empty() and dirt.has_residue and dirt.held_amount == 6.0, "Удержание над столешницей не собрало второй участок")
	_expect(_shift.get_node("World/SurfaceDirt").get_child_count() == 0, "Второе пятно осталось после сбора")
	_shift._camera_rig.select_view(&"cleaning")
	await process_frame
	await process_frame
	point = camera.unproject_position(trash.global_position)
	_send_button(point, true)
	_send_button(point, false)
	_expect(not dirt.has_residue, "После полной выгрузки остались следы")
	_expect(_shift.economy.expenses == expenses and _shift.inventory.stock(&"chicken").remaining == 680.0, "Мышиная уборка изменила расходы/запас")
	_shift._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	await _capture_cleaning("clean")
	# Новый вход сбрасывает и поверхность, и содержимое лопатки.
	dirt.deposit(&"chicken", 1.0, Vector3.ZERO)
	dirt.collect(Vector3.ZERO, 1.0)
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Повторный вход не выполнен")
	await _settle()
	_shift = current_scene as ShiftController
	_expect(not _shift.preparation.model.dirt.has_residue and _shift.preparation.model.dirt.held_amount == 0.0, "Новая сцена унаследовала остатки")


func _test_puddle_geometry(board_spill: Vector3, counter_spill: Vector3) -> void:
	var world: Node = _shift.get_node("World")
	var board: MeshInstance3D = world.get_node("Kitchen/Stations/Board1/Board")
	var counter: MeshInstance3D = world.get_node("Kitchen/MainCounter/Surface")
	for puddle: MeshInstance3D in world.get_node("SurfaceDirt").get_children():
		var position: Vector3 = puddle.get_meta(&"deposit_position")
		var expected: MeshInstance3D = board if position == board_spill else counter
		var expected_point: Vector3 = board_spill if expected == board else counter_spill
		_expect(position.is_equal_approx(expected_point), "Лужа не привязана к точке пролива")
		var top: float = expected.mesh.get_aabb().end.y
		var bounds: AABB = puddle.mesh.get_aabb()
		_expect(puddle.global_transform.is_equal_approx(expected.global_transform), "Лужа смещена относительно поверхности")
		_expect(bounds.size.y < 0.0001 and is_equal_approx(bounds.position.y, top + SurfaceController.TOP_GAP), "Лужа проваливается или висит над поверхностью")
		_expect(bounds.size.x > 0.03 and bounds.size.x < 0.15 and bounds.size.z > 0.03 and bounds.size.z < 0.15, "Лужа вышла за разумные размеры")
		_expect(puddle.mesh.get_faces().size() > 6, "У лужи нет фигурного контура")


func _capture_cleaning(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	if DisplayServer.get_name() == "headless":
		_expect(false, "Для кадров нужен настоящий рендерер")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/residue-puddles"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/residue-puddles/%s.png" % id) == OK, "Не сохранён кадр уборки")
