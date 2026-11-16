extends SceneTree
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var menu := MenuService.new(catalog)
	var orders := OrderService.new()
	var generator := OrderGenerator.new(catalog, orders, menu, 12345)
	var other_orders := OrderService.new()
	var other := OrderGenerator.new(catalog, other_orders, MenuService.new(catalog), 12345)
	for index: int in range(50):
		var order: Dictionary = generator.generate()
		expect(not order.is_empty() and order == other.generate(), "Seed не воспроизводит состав/цену")
		var ids: Dictionary = {}
		for line: Dictionary in order.lines:
			expect(not ids.has(line.id), "Повтор ингредиента")
			ids[line.id] = true
	var first: Dictionary = orders.snapshot(&"1")
	for ingredient: IngredientDefinition in catalog.ingredients:
		menu.set_enabled(ingredient.id, false)
	expect(menu.enabled(&"plain_lavash") and menu.enabled(&"mystery_filling"), "Резерв выключен")
	var reserve: Dictionary = generator.generate()
	expect(reserve.lines.size() == 2, "Пустые категории не пропущены")
	expect(orders.snapshot(&"1") == first, "Старый чек изменён меню")
	var economy := EconomyService.new()
	var inventory: InventoryService = InventoryService.create(catalog, economy).inventory
	menu.set_enabled(&"chicken", true)
	inventory.consume(&"deplete", &"chicken", 99999.0)
	expect(menu.enabled(&"chicken"), "Нулевой запас автоматически выключил меню")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	await click(shift.menu_panel.get_node("MenuButton"))
	expect(shift.menu_panel.is_open(), "Меню не открывается мышью")
	await click(shift.menu_panel.find_child("chicken", true, false))
	expect(not shift.menu.enabled(&"chicken"), "Переключатель не меняет меню")
	await click(shift.menu_panel.find_child("Generate", true, false))
	expect(not shift.orders.snapshot(&"3").is_empty() and shift.receipt.has_node("ReceiptButton3"), "Генератор UI не создал доступный чек")
	await click(shift.menu_panel.find_child("Close", true, false))
	expect(not shift.menu_panel.is_open(), "Меню не закрывается")
	if failures == 0: print("PASS: меню и генератор (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)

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
