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
		var seconds: float = 2.0 if definition.category == "sauce" else 3.0
		_near(f.model.apply_ingredient(StringName("norm:%s" % id), &"board_1", id, Vector2(0.5, 0.5), seconds), definition.base_amount.value, "Норма продукта %s" % id)
		_near(f.model.draft(&"board_1").actual[id], definition.base_amount.value, "Фактический ID %s" % id)
		var before: Dictionary = f.model.draft(&"board_1")
		_expect(f.model.apply_ingredient(StringName("norm:%s" % id), &"board_1", id, Vector2(0.7, 0.5), seconds) == 0.0 and before == f.model.draft(&"board_1"), "Повтор создал слой/переместил порцию")
	_expect(not f.model.can_apply(&"missing") and not f.model.can_apply(&"plain_lavash"), "Неизвестный продукт принят как начинка")
	var copy: Dictionary = f.model.draft(&"board_1")
	copy.layers[&"carrot"][0] = 999.0
	copy.actual[&"carrot"] = 999.0
	_expect(f.model.draft(&"board_1").layers[&"carrot"][0] == 0.0 and f.model.draft(&"board_1").actual[&"carrot"] == 30.0, "Снимок меняет продуктовый слой")
	var mixed := _ready_fixture()
	mixed.model.apply_meat(&"meat", &"board_1", Vector2(0.5, 0.5), 3.0)
	mixed.model.apply_ingredient(&"cucumber", &"board_1", &"cucumber", Vector2(0.5, 0.5), 3.0)
	mixed.model.apply_ingredient(&"sauce", &"board_1", &"basic_sauce", Vector2(0.5, 0.5), 2.0)
	var expense: float = mixed.economy.expenses
	_near(mixed.model.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.3, 0.5), 130.0), 130.0, "Перенос смешанной начинки")
	mixed.model.remove_filling(&"board_1", Vector2(0.3, 0.5), 65.0)
	var state: Dictionary = mixed.model.draft(&"board_1")
	_expect(state.actual[&"chicken"] == 50.0 and state.actual[&"cucumber"] == 15.0 and state.actual[&"basic_sauce"] == 20.0, "Лопатка смешала ID/стёрла соус")
	_expect(state.waste_by_ingredient[&"chicken"] == 50.0 and state.waste_by_ingredient[&"cucumber"] == 15.0 and mixed.economy.expenses == expense, "Отходы/стоимость смешанной начинки")
	var empty := _ready_fixture()
	empty.inventory.consume(&"previous", &"cucumber", 239.75)
	_near(empty.model.apply_ingredient(&"last", &"board_1", &"cucumber", Vector2(0.5, 0.5), 3.0), 0.25, "Последний дробный остаток овоща")
	_expect(empty.model.apply_ingredient(&"zero", &"board_1", &"cucumber", Vector2(0.5, 0.5), 3.0) == 0.0, "Пустой овощной контейнер наносит продукт")


func _test_sauce_and_full_order() -> void:
	var still := _ready_fixture()
	var moving := _ready_fixture()
	still.model.apply_ingredient(&"still", &"board_1", &"basic_sauce", Vector2(0.5, 0.5), 2.0)
	var step: int = 0
	for row: int in range(1, PreparationService.ROWS - 1):
		for column: int in range(1, PreparationService.COLUMNS - 1):
			var uv := Vector2((column + 0.5) / PreparationService.COLUMNS, (row + 0.5) / PreparationService.ROWS)
			moving.model.apply_ingredient(StringName("sauce:%d" % step), &"board_1", &"basic_sauce", uv, 2.0 / 35.0)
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
			moving.model.apply_ingredient(StringName("fill:%s:%d" % [id, column]), &"board_1", id, Vector2((column + 0.5) / 9.0, 0.5), 3.0 / 7.0)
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
	await _click_area(&"basic_sauce")
	var point: Vector2 = _board_point(Vector2(0.5, 0.5))
	_send_button(point, true)
	_shift.session.advance(2.0)
	_send_button(point, false)
	_near(_shift.preparation.model.draft(&"board_1").actual[&"basic_sauce"], 20.0, "UI не наносит соус по времени")
	var coverage: float = _shift.preparation.model._dish(&"board_1").sauce_coverage(&"basic_sauce")
	await _capture_sauce("stationary")
	await _open_working_scene()
	await _click_area(&"basic_sauce")
	_send_button(_board_point(Vector2(0.5, 0.5)), true)
	for row: int in range(1, 6):
		for column: int in range(1, 8):
			_motion(_board_point(Vector2((column + 0.5) / 9.0, (row + 0.5) / 7.0)))
			_shift.session.advance(2.0 / 35.0)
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
	await _capture_sauce("ingredients")
	var text: String = (_shift.get_node("Overlay/PreparationStatus/Tools/Readout") as Label).text
	_expect(text.contains("Чесночный") and not text.contains("Неверный состав") and not text.contains("не заказан"), "Прогресс раскрывает правильность состава")


func _capture_sauce(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t13"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t13/%s.png" % id) == OK, "Снимок T13 не записан")
