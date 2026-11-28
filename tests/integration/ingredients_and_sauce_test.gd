extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	_test_ingredients()
	_test_sauce_and_full_order()
	await _test_sauce_ui()
	if _failures == 0:
		print("PASS: добавки, соусы и покрытие (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_ingredients() -> void:
	var f := _ready_fixture()
	for id: StringName in [&"cucumber", &"pickled_cucumber", &"carrot", &"fries", &"basic_sauce", &"cheese_sauce", &"garlic_sauce"]:
		var definition: IngredientDefinition = _catalog.find_ingredient(id)
		var seconds: float = 4.0 if definition.category == "sauce" else 4.5
		if definition.category == "sauce":
			var remaining: float = f.inventory.stock(id).remaining
			_near(f.model.spill(StringName("half:%s" % id), id, Vector3(0.4, 1.03, 0), 2.0), definition.base_amount.value / 2.0, "Расход соуса мимо лаваша за две секунды")
			_near(f.inventory.stock(id).remaining, remaining - definition.base_amount.value / 2.0, "Запас соуса не уменьшился на половину порции")
		_near(f.model.apply_ingredient(StringName("norm:%s" % id), &"board_1", id, Vector2(0.5, 0.5), seconds), definition.base_amount.value, "Норма продукта %s" % id)
		_near(f.model.draft(&"board_1").actual[id], definition.base_amount.value, "Фактический ID %s" % id)
		var before: Dictionary = f.model.draft(&"board_1")
		_expect(f.model.apply_ingredient(StringName("norm:%s" % id), &"board_1", id, Vector2(0.7, 0.5), seconds) == 0.0 and before == f.model.draft(&"board_1"), "Повтор создал слой/переместил порцию")
	_expect(not f.model.can_apply(&"missing") and not f.model.can_apply(&"plain_lavash"), "Неизвестный продукт принят как начинка")
	var copy: Dictionary = f.model.draft(&"board_1")
	copy.layers[&"carrot"][0] = 999.0
	copy.actual[&"carrot"] = 999.0
	copy.sauce_positions[&"basic_sauce"][0] = Vector2.ZERO
	_expect(f.model.draft(&"board_1").layers[&"carrot"][0] == 0.0 and f.model.draft(&"board_1").actual[&"carrot"] == 30.0, "Снимок меняет продуктовый слой")
	_expect(f.model.draft(&"board_1").sauce_positions[&"basic_sauce"][0] == Vector2(0.5, 0.5), "Снимок меняет точку нанесения соуса")
	var mixed := _ready_fixture()
	mixed.model.apply_meat(&"meat", &"board_1", Vector2(0.5, 0.5), 4.5)
	mixed.model.apply_ingredient(&"cucumber", &"board_1", &"cucumber", Vector2(0.5, 0.5), 4.5)
	mixed.model.apply_ingredient(&"sauce", &"board_1", &"basic_sauce", Vector2(0.5, 0.5), 4.0)
	var expense: float = mixed.economy.expenses
	_near(mixed.model.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.3, 0.5), 130.0), 130.0, "Перенос смешанной начинки")
	mixed.model.remove_filling(&"board_1", Vector2(0.3, 0.5), 65.0)
	var state: Dictionary = mixed.model.draft(&"board_1")
	_expect(state.actual[&"chicken"] == 50.0 and state.actual[&"cucumber"] == 15.0 and state.actual[&"basic_sauce"] == 20.0, "Лопатка смешала ID/стёрла соус")
	_expect(state.waste_by_ingredient[&"chicken"] == 50.0 and state.waste_by_ingredient[&"cucumber"] == 15.0 and mixed.economy.expenses == expense, "Отходы/стоимость смешанной начинки")
	var empty := _ready_fixture()
	empty.inventory.consume(&"previous", &"cucumber", 239.75)
	_near(empty.model.apply_ingredient(&"last", &"board_1", &"cucumber", Vector2(0.5, 0.5), 4.5), 0.25, "Последний дробный остаток овоща")
	_expect(empty.model.apply_ingredient(&"zero", &"board_1", &"cucumber", Vector2(0.5, 0.5), 4.5) == 0.0, "Пустой овощной контейнер наносит продукт")


func _test_sauce_and_full_order() -> void:
	var still := _ready_fixture()
	var moving := _ready_fixture()
	still.model.apply_ingredient(&"still", &"board_1", &"basic_sauce", Vector2(0.5, 0.5), 4.0)
	var step: int = 0
	for row: int in range(1, PreparationService.ROWS - 1):
		for column: int in range(1, PreparationService.COLUMNS - 1):
			var uv := Vector2((column + 0.5) / PreparationService.COLUMNS, (row + 0.5) / PreparationService.ROWS)
			moving.model.apply_ingredient(StringName("sauce:%d" % step), &"board_1", &"basic_sauce", uv, 4.0 / 35.0)
			step += 1
	_near(still.model.draft(&"board_1").actual[&"basic_sauce"], moving.model.draft(&"board_1").actual[&"basic_sauce"], "Траектория изменила количество соуса")
	_near(still.economy.expenses, moving.economy.expenses, "Траектория изменила расход")
	_near(still.model._dish(&"board_1").sauce_coverage(&"basic_sauce"), 1.0 / 35.0, "Точка не должна покрывать весь центр")
	_near(moving.model._dish(&"board_1").sauce_coverage(&"basic_sauce"), 1.0, "Движение не покрывает центр")
	var source: Dictionary = moving.model.source(&"basic_sauce")
	_near(source.base_amount, 20.0, "Норма соуса изменилась")
	# Полный фиксированный заказ: настоящий расход, без автодобавления.
	for id: StringName in [&"chicken", &"cucumber", &"carrot"]:
		for column: int in range(1, 8):
			moving.model.apply_ingredient(StringName("fill:%s:%d" % [id, column]), &"board_1", id, Vector2((column + 0.5) / 9.0, 0.5), 4.5 / 7.0)
	_near(moving.economy.expenses, 55.0, "Полный состав должен реально стоить 55")
	var flow := OrderFulfillmentService.new(moving.orders, moving.model, moving.economy, _catalog)
	Folding.complete(flow, &"1")
	Carrying.move(flow, &"1", &"grill_1")
	flow.advance(20.0, flow.elapsed + 20.0)
	Carrying.move(flow, &"1", &"delivery_1")
	_expect(flow.serve(&"1") and flow.result(&"1").score == 100, "Реальное покрытие/состав не дошли до оценки")
	_near(moving.economy.profit, 137.0, "Прибыль полного заказа")


func _test_sauce_ui() -> void:
	await _open_working_scene()
	var point: Vector2 = _board_point(Vector2(0.5, 0.5))
	await _test_sauce_animation()
	_near(_shift.preparation.model.draft(&"board_1").actual[&"basic_sauce"], 20.0, "UI не наносит соус по времени")
	var coverage: float = _shift.preparation.model._dish(&"board_1").sauce_coverage(&"basic_sauce")
	await _capture_sauce("stationary")
	await _open_working_scene()
	await _click_area(&"basic_sauce")
	_send_button(_board_point(Vector2(0.5, 0.5)), true)
	for row: int in range(1, 6):
		for column: int in range(1, 8):
			_motion(_board_point(Vector2((column + 0.5) / 9.0, (row + 0.5) / 7.0)))
			_shift.session.advance(4.0 / 35.0)
	_send_button(point, false)
	_near(_shift.preparation.model.draft(&"board_1").actual[&"basic_sauce"], 20.0, "Движение мыши изменило объём соуса")
	_expect(_shift.preparation.model._dish(&"board_1").sauce_coverage(&"basic_sauce") > coverage, "Движение мыши не изменяет покрытие")
	await _capture_sauce("distributed")
	var ids: Array[StringName] = [&"cucumber", &"pickled_cucumber", &"carrot", &"fries", &"cheese_sauce", &"garlic_sauce"]
	for index: int in range(ids.size()):
		var id: StringName = ids[index]
		await _click_area(id)
		var position: Vector2 = _board_point(Vector2(0.28 + (index % 3) * 0.22, 0.28 if index < 3 else 0.72))
		_send_button(position, true)
		_shift.session.advance(0.6)
		_send_button(position, false)
		_expect(_shift.preparation.model.draft(&"board_1").actual.has(id), "Слой не создан через UI: %s" % id)
		if _catalog.find_ingredient(id).category == "sauce":
			var filling: FillingView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView/Filling")
			_expect(not filling._sauce_drops.get(id, {}).is_empty(), "Вариант соуса появился без капли: %s" % id)
	await _capture_sauce("ingredients")
	var text: String = _shift.preparation._portion_labels[&"board_1"].text
	_expect(text.contains("Чесночный") and not text.contains("%"), "Прогресс раскрывает правильность состава")


func _test_sauce_animation() -> void:
	_shift._camera_rig.set_process(false)
	var model: PreparationService = _shift.preparation.model
	model.apply_meat(&"test:support", &"board_1", Vector2(0.5, 0.5), 0.3)
	_shift.preparation.sync_views()
	await _click_area(&"basic_sauce")
	var filling: FillingView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView/Filling")
	var solid_top: float = filling.settled_top
	var piece: FillingView.Piece = filling._pieces[&"chicken"].values()[0]
	var first_center := Vector2(piece.center.x, piece.center.z)
	var local_top: float = piece.center.y + piece.size.y * 0.5
	var first_uv: Vector2 = first_center / PreparationService.LAVASH_SIZE + Vector2(0.5, 0.5)
	var point: Vector2 = _board_point(first_uv)
	var cost: float = _shift.economy.expenses
	var bottle: SauceBottle = _shift.preparation._sauce_bottles[&"basic_sauce"]
	var rest: Transform3D = bottle.transform
	var level: float = bottle._reservoir.scale.y
	_send_button(point, true)
	_shift.session.advance(2.0)
	_expect(bottle._jet.visible and bottle.transform != rest and bottle._reservoir.scale.y < level,
		"Струя не появилась из бутылки или уровень не изменился")
	_send_button(point, false)
	_expect(not bottle._jet.visible and bottle.transform.is_equal_approx(rest), "Бутылка не вернулась на стол после отпускания")
	var drops: Dictionary = filling._sauce_drops.get(&"basic_sauce", {})
	_expect(drops.size() == 1, "Нанесение на лаваш не запустило каплю")
	if drops.is_empty():
		return
	var drop: FillingView.SauceDrop = drops.values()[0]
	_expect(drop.mark.mesh.get_faces().size() >= 198, "В кляксе на лаваше нет общего контура и двух брызг")
	var initial_width: float = drop.mark.scale.x
	_expect(drop.replaces_patch and drop.mark.position.y > solid_top + 0.15,
		"Капля сразу появилась на начинке")
	_expect(drop.resting.origin.y - FillingView.SAUCE_HEIGHT * 0.5 >= local_top - 0.0001, "Соус осел внутри начинки")
	_expect(Vector2(drop.mark.position.x, drop.mark.position.z).distance_to(first_center) < 0.0001, "Капля падает в стороне от курсора")
	_expect(Vector2(drop.resting.origin.x, drop.resting.origin.z).distance_to(first_center) < 0.0001, "Капля сместилась при приземлении")
	_expect(drop.mark._rebound == 0.0 and drop.mark._spread > 0.0, "Соус не использует анимацию жидкости")
	for frame: int in range(5):
		await physics_frame
	await _capture_sauce("falling")
	var paused_at: float = drop.mark._elapsed
	_shift.session.pause()
	for frame: int in range(4):
		await physics_frame
	_expect(drop.mark._elapsed == paused_at, "Капля продолжила движение на паузе")
	_shift.session.resume()
	for frame: int in range(13):
		await physics_frame
	_near(drop.mark.position.y, drop.resting.origin.y, "Соус не приземлился на начинку")
	_expect(drop.mark.scale.x > initial_width, "Капля не растеклась")
	await _capture_sauce("spreading")
	for frame: int in range(35):
		await physics_frame
	_expect(drops.is_empty(), "Капля осталась после окончания анимации")
	var runoff: MeshInstance3D = filling._runoff_marks[&"basic_sauce"].get(0)
	_expect(runoff != null, "Капля не потекла с приподнятой начинки")
	if runoff != null:
		await create_timer(FillingView.RUNOFF_SECONDS + 0.1).timeout
		_expect(runoff.position.y < local_top and Vector2(runoff.position.x, runoff.position.z).distance_to(first_center) > 0.03,
			"Соус не спустился с начинки и не растёкся по лавашу")
	await _capture_sauce("landed")

	_send_button(point, true)
	_shift.session.advance(1.0)
	var repeat: FillingView.SauceDrop = drops.get(0)
	_expect(repeat != null and not repeat.replaces_patch, "Повторная капля не появилась поверх нанесённого слоя")
	_shift.session.advance(0.5)
	_send_button(point, false)
	_expect(drops.size() == 1 and drops.get(0) == repeat, "Долгое удержание перезапускает текущую каплю")
	var second_uv := Vector2(0.54, 0.55) if first_uv.x <= 0.5 else Vector2(0.46, 0.45)
	var second_center: Vector2 = (second_uv - Vector2(0.5, 0.5)) * PreparationService.LAVASH_SIZE
	var second_point: Vector2 = _board_point(second_uv)
	_send_button(second_point, true)
	_motion(_board_point(Vector2(0.60, 0.60)))
	_shift.session.advance(0.5)
	_send_button(second_point, false)
	var second: FillingView.SauceDrop = drops.get(1)
	_expect(second != null and Vector2(second.resting.origin.x, second.resting.origin.z).distance_to(second_center) < 0.0001,
		"Второй клик в той же ячейке не создал каплю в точке курсора")
	_near(model._dish(&"board_1").sauce_coverage(&"basic_sauce"), 1.0 / 35.0, "Визуальные капли изменили покрытие рецепта")
	_near(_shift.economy.expenses - cost, 3.0, "Анимация изменила стоимость соуса")
	_expect(_shift.fulfillment.fold_edge(&"1", &"left"), "Не начался сгиб для проверки капли")
	_shift.preparation.sync_views()
	_expect(drops.is_empty() and filling._layers[&"basic_sauce"].visible_instance_count == 2,
		"Сгиб оставил каплю в воздухе или удалил соус")


func _capture_sauce(id: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--capture-sauce-animation" not in args and "--capture" not in args:
		return
	var folder: String = "user://sauce-animation" if "--capture-sauce-animation" in args else "res://docs/test_reports/t13"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(folder.path_join(id + ".png")) == OK, "Снимок T13 не записан")
