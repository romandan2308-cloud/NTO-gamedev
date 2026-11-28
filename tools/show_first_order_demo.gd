extends SceneTree


func _initialize() -> void:
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	if not loaded.is_valid():
		push_error("Каталог первого заказа не загружен")
		quit(1)
		return
	var economy := EconomyService.new()
	var inventory: InventoryService = InventoryService.create(loaded.catalog, economy).inventory
	var orders := OrderService.new()
	orders.create_order(&"1", loaded.catalog, &"medium", [&"chicken", &"plain_lavash", &"cucumber", &"carrot", &"basic_sauce"])
	var preparation := PreparationService.new(orders, inventory, loaded.catalog)
	var flow := OrderFulfillmentService.new(orders, preparation, economy, loaded.catalog)
	preparation.place_lavash(&"board_1", &"plain_lavash")
	var portion_seconds: float = loaded.catalog.balance.ingredient_application_seconds.value
	preparation.apply_meat(&"demo:meat", &"board_1", Vector2(0.5, 0.5), portion_seconds)
	flow.advance(portion_seconds, portion_seconds)
	print("Первый заказ: реальный расход и временные кнопочные сгиб/перенос, один гриль.")
	print("Таблица цен и формулы оценки provisional; неподвижное нанесение создаёт высокую кучку T12. Овощи/соусы здесь не наносятся.")
	print("До приготовления: %s" % JSON.stringify(flow.dish(&"1")))
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		if not flow.fold_edge(&"1", edge):
			push_error(flow.last_error)
			quit(1)
			return
		flow.advance(DishModel.GEOMETRY.fold_seconds, flow.elapsed + DishModel.GEOMETRY.fold_seconds)
	flow.pickup(&"1")
	flow.drop(&"grill_1")
	flow.advance(20.0, flow.elapsed + 20.0)
	flow.pickup(&"1")
	flow.drop(&"delivery_1")
	if not flow.serve(&"1"):
		push_error(flow.last_error)
		quit(1)
		return
	var feedback: Dictionary = flow.result(&"1")
	print("После выдачи: %s" % JSON.stringify(feedback))
	print("Выручка %.2f, расход %.2f, прибыль %.2f, курицы осталось %.2f" % [economy.revenue, economy.expenses, economy.profit, inventory.stock(&"chicken").remaining])
	var repeated: bool = flow.serve(&"1")
	print("Повторная выдача: %s; выручка %.2f" % [repeated, economy.revenue])
	if repeated or feedback.score != 60 or economy.revenue != 192.0 or economy.expenses != 43.0 or economy.entries().size() != 3:
		push_error("Контроль первого заказа не совпал; проверьте изменения provisional-баланса")
		quit(1)
		return
	print("VALID: первый заказ выдан и оплачен один раз")
	quit(0)
