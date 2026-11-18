extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(90.0 if "--capture" in OS.get_cmdline_user_args() else 25.0).timeout.connect(func() -> void:
		push_error("Сценарий параллельной готовки превысил лимит времени")
		await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	_test_assortment()
	print("Проверен ассортимент: три размера и все продукты")
	await _test_two_orders()
	await _test_whole_dish_trash()
	if _failures == 0:
		print("PASS: ассортимент и параллельная готовка (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_assortment() -> void:
	var meats: Array[StringName] = [&"chicken", &"beef", &"mystery_filling"]
	var sauces: Array[StringName] = [&"basic_sauce", &"cheese_sauce", &"garlic_sauce"]
	for size: PortionSizeDefinition in _catalog.sizes:
		for index: int in range(3):
			var orders := OrderService.new()
			var economy := EconomyService.new()
			var inventory: InventoryService = InventoryService.create(_catalog, economy).inventory
			var model := PreparationService.new(orders, inventory, _catalog)
			var lavash: StringName = &"cheese_lavash" if index == 1 else &"plain_lavash"
			var recipe: Array[StringName] = [meats[index], lavash, sauces[index], &"cucumber", &"pickled_cucumber", &"carrot", &"fries"]
			_expect(orders.create_order(&"1", _catalog, size.id, recipe) and orders.bind_board(&"1", &"board_1"), "Не создан состав/размер %s" % size.id)
			_expect(model.place_lavash(&"board_1", lavash), "Не уложен лаваш %s" % lavash)
			var expense: float = _catalog.find_ingredient(lavash).cost_per_portion.value
			for id: StringName in recipe:
				if id == lavash:
					continue
				var ingredient: IngredientDefinition = _catalog.find_ingredient(id)
				var source: Dictionary = model.source(id)
				var amount: float = source.base_amount * size.multiplier.value
				_near(model.apply_ingredient(StringName("all:%s" % id), &"board_1", id, Vector2.ONE * 0.5, amount / source.rate), amount, "Количество %s/%s" % [size.id, id])
				_near(model.draft(&"board_1").actual[id], amount, "Состав %s/%s" % [size.id, id])
				if not ingredient.unlimited:
					_near(inventory.stock(id).remaining, ingredient.initial_stock.value * ingredient.base_amount.value - amount, "Остаток %s/%s" % [size.id, id])
				expense += ingredient.cost_per_portion.value * size.multiplier.value
			_near(economy.expenses, expense, "Расход полного состава")
			_expect(model.draft(&"board_1").lavash_id == lavash, "Потерян вид листа")


func _test_two_orders() -> void:
	await _open_working_scene()
	_expect(_shift.orders.snapshots().size() == 2, "Нет двух фиксированных заказов")
	_expect(_shift.fulfillment_panel.find_child("Discard", true, false) == null, "Временный обход выбрасывания остался")
	await _click(_shift.receipt.get_node("ReceiptButton2"))
	_expect(_shift.receipt.order_id == &"2", "Открыт чужой чек")
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Board2"))
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	await _click_area(&"cheese_lavash")
	_press_board(2, Vector2.ONE * 0.5, true)
	_press_board(2, Vector2.ONE * 0.5, false)
	_expect(_shift.preparation.model.draft(&"board_2").lavash_id == &"cheese_lavash", "Сырный лист недоступен мышью на второй доске")
	await _paint_recipe(&"1", 1)
	await _paint_recipe(&"2", 2)
	print("Собраны два заказа событиями мыши")
	var one: Dictionary = _shift.fulfillment.dish(&"1")
	var two: Dictionary = _shift.fulfillment.dish(&"2")
	_expect(one.id != two.id and one.actual.has(&"chicken") and not one.actual.has(&"beef") and two.actual.has(&"beef") and not two.actual.has(&"chicken"), "ID/мясо двух блюд смешались")
	_near(one.actual[&"chicken"], 100.0, "Норма среднего")
	_near(two.actual[&"beef"], 125.0, "Норма большого")
	_near(_shift.inventory.stock(&"beef").remaining, 375.0, "Неверный общий запас говядины")
	await _capture_parallel("boards")
	await _fold_order(&"1", 1)
	await _fold_order(&"2", 2)
	await _move(&"board_1", &"grill_1")
	await _move(&"board_2", &"grill_2")
	_shift.session.advance(20.0)
	_expect(_shift.fulfillment.dish(&"1").reached_target and not _shift.fulfillment.dish(&"2").reached_target, "Два режима/цели нагрева смешались")
	_shift._camera_rig.select_view(&"grill")
	await process_frame
	await process_frame
	await _capture_parallel("grills")
	await _move(&"grill_1", &"delivery_1")
	_shift.session.advance(10.0)
	_near(_shift.fulfillment.dish(&"1").heat, 20.0, "Снятый поднос продолжил нагреваться")
	_near(_shift.fulfillment.dish(&"2").heat, 40.0, "Второй гриль не продолжил нагрев")
	await _move(&"grill_2", &"delivery_2")
	_expect(_shift.fulfillment.at_slot(&"delivery_1").id == one.id and _shift.fulfillment.at_slot(&"delivery_2").id == two.id, "Подносы потеряли идентичность")
	var expense: float = _shift.economy.expenses
	for id: StringName in [&"2", &"1"]:
		await _click(_shift.fulfillment_panel.get_node("DishButton2" if id == &"2" else "DishButton"))
		_expect(_shift.fulfillment_panel.order_id == id, "Выбран чужой заказ для выдачи")
		await _click(_shift.fulfillment_panel.find_child("Serve", true, false))
		var feedback: Dictionary = _shift.fulfillment.result(id)
		_expect(_shift.orders.snapshot(id).state == "served" and feedback.success, "Полный заказ №%s: %s" % [id, str(feedback)])
		for category: StringName in feedback.penalties:
			if category != &"waiting":
				_near(feedback.penalties[category], 0.0, "Штраф приготовления №%s/%s" % [id, category])
		_expect(feedback.penalties.waiting > 0.0, "Два заказа не учли фактическое ожидание")
		if id == &"2":
			_expect(_shift.orders.snapshot(&"1").state == "active" and _shift.fulfillment.result(&"1").is_empty(), "Обратная выдача завершила первый заказ")
		await _click(_shift.fulfillment_panel.find_child("Close", true, false))
	_near(_shift.economy.revenue, _shift.orders.snapshot(&"1").price + _shift.orders.snapshot(&"2").price, "Оплата двух заказов")
	_near(_shift.economy.expenses, expense, "Выдача повторно списала продукты")
	_expect(not _shift.fulfillment.serve(&"2") and not _shift.fulfillment.serve(&"1") and _shift.fulfillment.all_dishes().is_empty(), "Повтор выдачи/призрачные блюда")
	_shift._camera_rig.select_view(&"overview")
	await _capture_parallel("served")


func _paint_recipe(id: StringName, board: int) -> void:
	for line: Dictionary in _shift.orders.snapshot(id).lines:
		var source: Dictionary = _shift.preparation.model.source(line.id)
		if source.category == &"lavash":
			continue
		await _click_area(line.id)
		var duration: float = line.amount / source.rate / 35.0
		_press_board(board, Vector2(1.5 / 9.0, 1.5 / 7.0), true)
		for row: int in range(5):
			for column: int in range(7):
				_motion(_point(board, Vector2((column + 1.5) / 9.0, (row + 1.5) / 7.0)))
				_shift.session.advance(duration)
		_press_board(board, Vector2.ONE * 0.5, false)
		_near(_shift.preparation.model.draft(StringName("board_%d" % board)).actual.get(line.id, 0.0), line.amount, "Мышь нанесла неверное количество %s/%s" % [id, line.id])


func _fold_order(id: StringName, board: int) -> void:
	await _click(_shift.fulfillment_panel.get_node("DishButton2" if id == &"2" else "DishButton"))
	await _click(_shift.fulfillment_panel.find_child("Fold", true, false))
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		var area: Node3D = _shift.get_node("World/Kitchen/Stations/Board%d/Fold_%s" % [board, edge])
		var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
		var point: Vector2 = camera.unproject_position(area.global_position)
		_send_button(point, true)
		_send_button(point, false)
		_shift.session.advance(DishModel.GEOMETRY.fold_seconds)
		await _settle()
	_expect(_shift.fulfillment.dish(id).readiness == DishModel.Readiness.FOLDED, "Настоящие сгибы не завершены №%s" % id)


func _move(from: StringName, to: StringName) -> void:
	var rig: KitchenCameraRig = _shift.get_node("World/Kitchen/CameraRig")
	for slot: StringName in [from, to]:
		for area: Node in _shift.get_node("World/Kitchen/Stations").get_children():
			if area is KitchenFocusArea and area.station_id == slot:
				var point: Vector2 = rig.camera.unproject_position(area.to_global(Vector3(0, 0.22 if slot == from else 0, 0)))
				_send_button(point, true)
				_send_button(point, false)
				await _settle()


func _test_whole_dish_trash() -> void:
	await _open_working_scene()
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/Carry"))
	_press_board(1, Vector2.ONE * 0.5, true)
	_press_board(1, Vector2.ONE * 0.5, false)
	_expect(_shift.fulfillment.held_order == &"1", "Лист не поднят для мусора")
	_shift._camera_rig.select_view(&"cleaning")
	await process_frame
	await process_frame
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	var trash: Node3D = _shift.get_node("World/Kitchen/Stations/Trash")
	var point: Vector2 = camera.unproject_position(trash.global_position)
	_send_button(point, true)
	_send_button(point, false)
	_expect(_shift.fulfillment.dish(&"1").is_empty() and _shift.fulfillment.held_order.is_empty(), "Перенос в мусор не удалил блюдо")
	_expect(_shift.economy.expenses == 8.0 and _shift.inventory.recovered_amount == 0.0 and _shift.preparation.model.recycling.charges == 3, "Целое блюдо вернуло продукты/попало в переработку")


func _press_board(board: int, uv: Vector2, pressed: bool) -> void:
	_send_button(_point(board, uv), pressed)


func _point(number: int, uv: Vector2) -> Vector2:
	var board: Node3D = _shift.get_node("World/Kitchen/Stations/Board%d" % number)
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	return camera.unproject_position(board.to_global(Vector3((uv.x - 0.5) * PreparationService.LAVASH_SIZE.x, 0.064, (uv.y - 0.5) * PreparationService.LAVASH_SIZE.y)))


func _capture_parallel(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	_expect(DisplayServer.get_name() != "headless", "Кадрам нужен рендерер")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t22"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t22/%s.png" % id) == OK, "Кадр не записан")
