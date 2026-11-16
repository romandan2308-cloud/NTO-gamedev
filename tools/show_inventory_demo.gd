extends SceneTree


func _initialize() -> void:
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	if not loaded.is_valid():
		push_error("Не удалось загрузить каталог: %s" % "; ".join(loaded.errors))
		quit(1)
		return
	var economy := EconomyService.new()
	var setup: InventoryService.SetupResult = InventoryService.create(loaded.catalog, economy)
	if not setup.is_valid():
		push_error("Не удалось создать запасы: %s" % "; ".join(setup.errors))
		quit(1)
		return
	var inventory: InventoryService = setup.inventory
	_print_stocks("Исходные остатки", inventory)
	print("\nМодельные команды T07 — без заказа, нанесения и кассы; баланс provisional:")
	var results: Array[EconomyService.Result] = [
		inventory.consume(&"demo:chicken", &"chicken", 125.0),
		inventory.consume(&"demo:chicken", &"chicken", 125.0),
		inventory.restore_recovered(&"demo:reserve", loaded.catalog.balance.recovered_meat_amount.value),
		inventory.consume(&"demo:mixed", &"mystery_filling", 150.0),
		inventory.consume(&"demo:sheet", &"plain_lavash", 1.0),
		economy.record_revenue(&"demo:sale", 192.0),
		economy.record_revenue(&"demo:sale", 192.0),
	]
	for result: EconomyService.Result in results:
		if not result.is_ok():
			push_error(result.error)
			quit(1)
			return
		print("%s — %s" % [result.entry["operation_id"], "повтор, без изменения" if result.status == EconomyService.Status.REPLAYED else "применено"])
	print("\nЖурнал фактически применённых операций:")
	for entry: Dictionary in economy.entries():
		if entry["kind"] == "consume":
			print("%s: %s, выдано %.4f, резерв %.4f, платно %.4f, расход %.8f" % [entry["operation_id"], entry["ingredient_id"], entry["amount"], entry["recovered_amount"], entry["paid_amount"], entry["expense"]])
		else:
			print("%s: %s %.4f, расход %.8f, выручка %.8f" % [entry["operation_id"], entry["kind"], entry["amount"], entry["expense"], entry["revenue"]])
	_print_stocks("Конечные остатки", inventory)
	print("\nРасходы: %.8f; выручка: %.8f; прибыль: %.8f" % [economy.expenses, economy.revenue, economy.profit])
	if economy.entries().size() != 5 or absf(economy.expenses - 59.25) > 1e-8 or economy.revenue != 192.0:
		push_error("Контрольный пример не совпал; проверьте изменения provisional-баланса")
		quit(1)
		return
	print("VALID: модель запасов и финансового журнала проверена")
	quit(0)


func _print_stocks(title: String, inventory: InventoryService) -> void:
	print("\n%s:" % title)
	for stock: Dictionary in inventory.stocks():
		var amount: String = "бесконечный платный источник" if stock["unlimited"] else "%.4f %s" % [stock["remaining"], stock["unit"]]
		print("%s: %s; резерв %.4f" % [stock["display_name"], amount, stock["recovered"]])
