extends "res://tests/integration/menu_generation_test.gd"
const Folding = preload("res://tests/support/folding_steps.gd")
const Carrying = preload("res://tests/support/carry_steps.gd")

func run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var orders := OrderService.new()
	var inventory: InventoryService = InventoryService.create(catalog, EconomyService.new()).inventory
	var queue := QueueService.new(orders, OrderGenerator.new(catalog, orders, inventory, 42))
	queue.start()
	queue.advance(queue.rules.approach_seconds)
	for index: int in range(1, 8):
		orders.cancel(StringName(str(index)))
		queue.advance(index * 50.0 + queue.rules.approach_seconds)
	expect(orders.snapshot(&"2").guest_type == &"courier" and orders.snapshot(&"2").patience_seconds == 90.0, "Курьер не имеет своего терпения")
	expect(orders.snapshot(&"5").guest_type == &"neighbour", "Нет соседки в очередности")
	expect(orders.snapshot(&"8").guest_type == &"crispy" and orders.snapshot(&"8").roast == &"crispy", "Любитель не просит хрустящую")
	expect(orders.snapshot(&"1").patience_seconds == 120.0 and orders.snapshot(&"3").guest_type == &"normal", "Профили перешли к другим гостям")
	var copy: Dictionary = orders.snapshot(&"2")
	copy.patience_seconds = 999.0
	expect(orders.snapshot(&"2").patience_seconds == 90.0, "Снимок изменил профиль")
	expect(score(catalog, &"normal", &"mystery_filling") == 80, "Подмена обычному")
	expect(score(catalog, &"neighbour", &"mystery_filling") == 70, "Подмена соседке")
	expect(score(catalog, &"normal", &"chicken", 0.0) == 70, "Недожаренность обычному")
	expect(score(catalog, &"crispy", &"chicken", 0.0) == 55, "Любитель не усиливает поджарку")
	expect(orders.snapshot(&"2").patience_seconds != orders.snapshot(&"1").patience_seconds, "Терпение гостей общее")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.set_shortcuts_visible(true)
	await process_frame
	await process_frame
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	shift.session.advance(50.0 + shift.queue.rules.approach_seconds)
	await click(shift.receipt.get_node("ReceiptButton2"))
	var label: Label = shift.receipt.get_node("Modal/CenterContainer/Content/TextScroll/Details")
	expect(label.text.contains("Курьер") and label.text.contains("доставке"), "Профиль/реплика отсутствуют в чеке")
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t26"))
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("res://docs/test_reports/t26/courier.png") == OK, "Кадр не записан")
	if failures == 0: print("PASS: постоянные гости (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)

func score(catalog: GameDataCatalog, type: StringName, meat: StringName, heat_seconds: float = 20.0) -> int:
	var orders := OrderService.new()
	orders.create_order(&"1", catalog, &"medium", [&"chicken", &"plain_lavash"])
	orders.configure_guest(&"1", 0.0, QueueService.GUESTS.profiles[type].patience, type)
	var money := EconomyService.new()
	var prep := PreparationService.new(orders, InventoryService.create(catalog, money).inventory, catalog)
	prep.place_lavash(&"board_1", &"plain_lavash")
	for column: int in range(1, 8):
		prep.apply_ingredient(StringName(str(column)), &"board_1", meat, Vector2((column + 0.5) / 9.0, 0.5), 4.5 / 7.0)
	var flow := OrderFulfillmentService.new(orders, prep, money, catalog)
	Folding.complete(flow, &"1")
	Carrying.move(flow, &"1", &"grill_1")
	flow.advance(heat_seconds, flow.elapsed + heat_seconds)
	Carrying.move(flow, &"1", &"delivery_1")
	if not flow.serve(&"1"): return -1
	return flow.result(&"1").score
