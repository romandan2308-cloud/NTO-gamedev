extends "res://tests/integration/menu_generation_test.gd"

func run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var orders := OrderService.new()
	var inventory: InventoryService = InventoryService.create(catalog, EconomyService.new()).inventory
	var queue := QueueService.new(orders, OrderGenerator.new(catalog, orders, inventory, 11))
	queue.start()
	queue.advance(50.0 + queue.rules.approach_seconds)
	orders.complete(&"1", 70.0)
	orders.complete(&"2", 70.0)
	queue.advance(60.0)
	expect(queue.interval == 40.0 and queue.next_due == 100.0, "Порог 2 пересчитал текущий интервал")
	queue.advance(100.0 + queue.rules.approach_seconds)
	expect(queue.next_due == 140.0 and orders.snapshot(&"3").arrived_at == 100.0 + queue.rules.approach_seconds, "Следующий интервал не ускорен")
	orders.complete(&"3", 69.0)
	for index: int in range(4, 7):
		queue.advance(queue.next_due + queue.rules.approach_seconds)
		orders.complete(StringName(str(index)), 70.0)
	queue.advance(230.0)
	expect(queue.interval == 30.0, "Порог 5 не включил интервал 30")
	var full_orders := OrderService.new()
	var full := QueueService.new(full_orders, OrderGenerator.new(catalog, full_orders, inventory, 22))
	full.start()
	full.advance(400.0)
	expect(full.active().size() == 2, "Переполнение")
	full_orders.cancel(&"1")
	full.advance(400.0)
	full.advance(400.0 + full.rules.approach_seconds - 0.01)
	expect(full.active().size() == 1 and not full.approaching().is_empty(), "Вместо подхода появился скрытый залп")
	full.advance(400.0 + full.rules.approach_seconds)
	expect(full.active().size() == 2, "Освобождённое место не приняло подошедшего гостя")
	var config := FlowRules.new()
	config.base_interval = 54.0
	var boundary_orders := OrderService.new()
	var boundary := QueueService.new(boundary_orders, OrderGenerator.new(catalog, boundary_orders, inventory, 33), config)
	boundary.start()
	boundary.advance(config.approach_seconds)
	for index: int in range(1, 10):
		boundary_orders.cancel(StringName(str(index)))
		boundary.advance(index * 54.0 + config.approach_seconds)
	boundary_orders.cancel(&"10")
	boundary.advance(540.0)
	boundary.advance(1000.0)
	expect(boundary_orders.snapshots().size() == 10, "Гость пришёл ровно в 540/после закрытия")
	var close_count: int = 0
	for event: Dictionary in boundary.events():
		if event.kind == "arrival": expect(event.time < 540.0, "Прибытие на границе")
		if event.kind == "closed": close_count += 1
	expect(close_count == 1, "Закрытие не идемпотентно")
	if failures == 0: print("PASS: расписание и закрытие приёма (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
