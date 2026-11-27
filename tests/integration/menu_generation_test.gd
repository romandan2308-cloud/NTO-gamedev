extends SceneTree
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	_test_generator(catalog)
	await _test_shift(catalog)
	if failures == 0: print("PASS: меню и генератор (%d проверок)" % checks)
	await AudioTestCleanup.finish(self, 0 if failures == 0 else 1)


func _test_generator(catalog: GameDataCatalog) -> void:
	var inventory: InventoryService = InventoryService.create(catalog, EconomyService.new()).inventory
	var orders := OrderService.new()
	var generator := OrderGenerator.new(catalog, orders, inventory, 12345)
	var other_orders := OrderService.new()
	var other_inventory: InventoryService = InventoryService.create(catalog, EconomyService.new()).inventory
	var other := OrderGenerator.new(catalog, other_orders, other_inventory, 12345)
	for index: int in range(50):
		var order: Dictionary = generator.generate()
		expect(not order.is_empty() and order == other.generate(), "Seed не воспроизводит состав/цену")
		var ids: Dictionary = {}
		for line: Dictionary in order.lines:
			expect(not ids.has(line.id), "Повтор ингредиента")
			ids[line.id] = true
		expect(int(ids.has(&"chicken")) + int(ids.has(&"beef")) + int(ids.has(&"mystery_filling")) == 1, "Нужна одна основная начинка")
		expect(ids.has(&"cucumber") != ids.has(&"pickled_cucumber"), "Нужен один вид огурца")
		expect(ids.has(&"fries") != ids.has(&"carrot"), "Нужна одна хрустяшка")
	var first: Dictionary = orders.snapshot(&"1")
	for stock: Dictionary in inventory.stocks():
		if not stock.unlimited:
			var id: StringName = stock.ingredient_id
			var result: EconomyService.Result = inventory.consume(StringName("deplete:%s" % id), id, stock.remaining)
			expect(result.is_ok() and not inventory.has_stock(id), "Закончился расход, но в меню остался %s" % id)
	var reserve: Dictionary = generator.generate()
	expect(not reserve.is_empty() and reserve.lines.size() == 2 and reserve.lines[0].id == &"mystery_filling"
		and reserve.lines[1].id == &"plain_lavash", "При исчерпании запасов потерялся резерв")
	expect(orders.snapshot(&"1") == first, "Исчерпание запасов изменило принятый чек")


func _test_shift(catalog: GameDataCatalog) -> void:
	expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Кухня не открылась")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	expect(not shift.get_node("Overlay").has_node("MenuPanel"), "В смене осталась кнопка ручного меню")
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	var queue: QueueService = shift.queue
	shift.session.advance(queue.rules.approach_seconds)
	var first: Dictionary = shift.orders.snapshot(&"1")
	expect(not first.is_empty(), "Первый гость не сделал заказ")
	if first.is_empty():
		return
	var sauce_id: StringName = &""
	for line: Dictionary in first.lines:
		if catalog.find_ingredient(line.id).category == "sauce":
			sauce_id = line.id
			break
	expect(not sauce_id.is_empty(), "В первом заказе не оказалось соуса для проверки")
	if sauce_id.is_empty():
		return
	shift.session.advance(queue.next_due - shift.session.shift_elapsed_seconds)
	expect(not queue.approaching().is_empty() and shift.orders.snapshot(&"2").is_empty(), "Гость получил чек до подхода")
	var stock: Dictionary = shift.inventory.stock(sauce_id)
	shift.inventory.consume(&"leave_last_drop", sauce_id, stock.remaining - 0.25)
	var menu := MenuService.new(catalog, shift.inventory)
	expect(sauce_id in menu.category(&"sauce"), "Дробный остаток исключён раньше нуля")
	var prep: PreparationService = shift.preparation.model
	expect(prep.place_lavash(&"board_1", &"plain_lavash"), "Не удалось положить лаваш для проверки расхода")
	var used: float = prep.apply_ingredient(&"use_last_drop", &"board_1", sauce_id, Vector2(0.5, 0.5), 0.25)
	expect(is_equal_approx(used, 0.25) and sauce_id not in menu.category(&"sauce"), "Последняя капля не исключила соус из ассортимента")
	shift.session.advance(queue.rules.approach_seconds)
	var second: Dictionary = shift.orders.snapshot(&"2")
	expect(not second.is_empty() and shift.receipt.has_node("ReceiptButton2"), "Подошедший гость не создал чек")
	for line: Dictionary in second.get("lines", []):
		expect(line.id != sauce_id, "Новый заказ содержит закончившийся соус")
	expect(shift.orders.snapshot(&"1") == first, "Состав или цена принятого чека изменились")

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func click(button: Button) -> void:
	var point: Vector2 = button.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame
	await process_frame
