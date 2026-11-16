extends "res://tests/integration/menu_generation_test.gd"
const Folding = preload("res://tests/support/folding_steps.gd")

func run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var orders := OrderService.new()
	orders.create_order(&"1", catalog, &"medium", [&"chicken", &"plain_lavash"])
	orders.bind_board(&"1", &"board_1")
	var money := EconomyService.new()
	var stock: InventoryService = InventoryService.create(catalog, money).inventory
	var prep := PreparationService.new(orders, stock, catalog)
	var flow := OrderFulfillmentService.new(orders, prep, money, catalog)
	prep.place_lavash(&"board_1", &"plain_lavash")
	prep.apply_meat(&"meat", &"board_1", Vector2(0.5, 0.5), 3.0)
	prep.remove_filling(&"board_1", Vector2(0.5, 0.5), 25.0)
	flow.discard(&"1")
	prep.spill(&"spill", &"chicken", Vector3(0, 1, 0), 1.5)
	var result := ShiftSummary.new()
	expect(result.capture(orders, money, flow, prep), "Результат не зафиксирован")
	var data: Dictionary = result.snapshot()
	expect(absf(data.expenses - 60.5) < 1e-8 and absf(data.breakdown.waste - 26.25) < 1e-8 and absf(data.breakdown.discarded - 34.25) < 1e-8, "Расшифровка повторно списала/потеряла стоимость")
	expect(data.mean_rating == null and data.unfinished.size() == 1, "Незавершённый заказ вошёл в среднее")
	data.expenses = 999.0
	data.journal.clear()
	expect(result.snapshot().expenses == 60.5 and not result.snapshot().journal.is_empty(), "Снимок результата изменяемый")
	expect(not result.capture(orders, money, flow, prep), "Повторное закрытие изменило итог")
	expect(not money.record_revenue(&"late", 100.0).is_ok() and not stock.consume(&"late-stock", &"chicken", 1.0).is_ok(), "После закрытия можно менять деньги")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.session.start_shift()
	for index: int in [1, 2]:
		var id := StringName(str(index))
		var board := StringName("board_%d" % index)
		shift.orders.bind_board(id, board)
		shift.preparation.model.place_lavash(board, &"plain_lavash")
		Folding.complete(shift.fulfillment, id)
	shift.session.advance(shift.fulfillment.elapsed)
	shift.fulfillment.pickup(&"2")
	shift.fulfillment.drop(&"grill_1")
	shift.fulfillment.pickup(&"1")
	shift.preparation.sync_views()
	await click(shift.receipt.get_node("ReceiptButton"))
	shift.session.advance(600.0)
	var final: Dictionary = shift.summary.snapshot()
	expect(shift.session.phase == ShiftSession.Phase.REPORT and not shift.receipt.is_open(), "Конец смены не закрыл чек/действия")
	expect(final.dishes.size() == 2 and final.unfinished.size() == 2 and final.expenses == 16.0, "Потеряны блюдо в руке/на гриле или расходы")
	expect(not shift.fulfillment.drop(&"delivery_1") and not shift.orders.cancel(&"1"), "Команды после 600 сек. доступны")
	expect(not shift.economy.record_revenue(&"post-close", 192.0).is_ok() and shift.summary.snapshot() == final, "Клик после закрытия добавил оплату")
	expect(not shift.fulfillment.set_grill_mode(&"grill_2", &"normal"), "После закрытия можно менять режим гриля")
	paused = false
	if failures == 0: print("PASS: закрытие смены и неизменяемый итог (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
