extends SceneTree

const IDS: Array[StringName] = [&"chicken", &"plain_lavash", &"cucumber", &"carrot", &"basic_sauce"]
var _checks: int = 0
var _failures: int = 0
var _world_presses: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(20.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_test_model()
	await _test_ui()
	if _failures == 0:
		print("PASS: заказ, чек и отмена (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_model() -> void:
	var catalog := ResourceLoader.load(GameDataCatalog.DEFAULT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GameDataCatalog
	var orders := OrderService.new()
	var ids: Array[StringName] = IDS.duplicate()
	_expect(orders.create_order(&"1", catalog, &"medium", ids), "Заказ не создан")
	_expect(orders.snapshot(&"1").price == 192.0, "Средний заказ должен стоить 192")
	var original: Dictionary = orders.snapshot(&"1")
	ids.clear()
	catalog.find_ingredient(&"chicken").display_name = "Изменённое имя"
	catalog.find_ingredient(&"chicken").base_amount.value = 1.0
	catalog.find_ingredient(&"chicken").price_addition.value = 1.0
	catalog.find_size(&"medium").multiplier.value = 2.0
	catalog.balance.base_work_price.value = 999.0
	_expect(orders.snapshot(&"1") == original, "Исходные параметры изменили заказ")
	var copy: Dictionary = orders.snapshot(&"1")
	copy.lines[0].name = "Подмена"
	copy.lines.clear()
	copy.price = 0
	copy.state = "cancelled"
	_expect(orders.snapshot(&"1") == original, "Снимок изменил внутренний заказ")
	_expect(not orders.create_order(&"1", catalog, &"medium", IDS), "Номер перезаписан")
	var fresh: GameDataCatalog = GameDataCatalog.load_checked().catalog
	_expect(orders.create_order(&"2", fresh, &"large", IDS, &"crispy"), "Большой заказ не создан")
	_expect(orders.snapshot(&"2").price == 224.0, "Неверная формула/округление большой цены")
	_expect(orders.snapshot(&"2").lines[0].amount == 125.0, "Размер не изменил мясо")
	_expect(orders.snapshot(&"2").lines[1].amount == 1.0, "Размер изменил число листов")
	_expect(not orders.create_order(&"bad", fresh, &"missing", IDS), "Принят неизвестный размер")
	_expect(not orders.create_order(&"bad", fresh, &"medium", [&"missing"]), "Принят неизвестный продукт")
	_expect(not orders.create_order(&"bad", fresh, &"medium", [&"chicken", &"chicken"]), "Принят повтор продукта")
	_expect(not orders.create_order(&"bad", fresh, &"medium", [&"chicken", &"beef"]), "Приняты два мяса")
	_expect(orders.board_order(&"board_1") == &"1" and orders.board_order(&"board_2") == &"2", "Первые два заказа не получили доски")
	for id: StringName in [&"3", &"4"]:
		_expect(orders.create_order(id, fresh, &"medium", IDS) and orders.snapshot(id).board_id == &"", "Заказ перехватил занятую доску")
	_expect(orders.cancel(&"1") and orders.cancel(&"1"), "Повторная отмена некорректна")
	_expect(orders.snapshot(&"1").rating == 0.0 and orders.snapshot(&"1").board_id == &"", "Отмена сохранила резерв доски")
	_expect(orders.board_order(&"board_1") == &"3" and orders.snapshot(&"4").board_id == &"", "Освободившаяся доска нарушила очередь")
	_expect(orders.complete(&"2", 100.0) and orders.board_order(&"board_2") == &"4", "Завершение заказа не продвинуло очередь")
	_expect(not orders.cancel(&"missing") and orders.snapshot(&"missing").is_empty(), "Принят неизвестный заказ")


func _test_ui() -> void:
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Не открылась смена")
	await _settle()
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.set_shortcuts_visible(true)
	shift.interaction.world_pressed.connect(func(_target: KitchenFocusArea, _point: Vector3) -> void: _world_presses += 1)
	var receipt: OrderReceipt = shift.receipt
	var rack: Node3D = shift.get_node("World/Kitchen/Stations/Receipts")
	_expect(not rack.has_node("Label"), "Над рейкой осталась надпись «Чеки»")
	var details: Label = receipt.get_node("Modal/CenterContainer/Content/TextScroll/Details")
	_expect(not receipt.is_open() and details.text.is_empty(), "Закрытый чек раскрывает состав")
	await _click(receipt.get_node("ReceiptButton"))
	_expect(receipt.is_open() and details.text.contains("Курица") and RegEx.create_from_string("[0-9₽]").search(details.text.replace("Доска 1", "")) == null, "Крупный чек потерял состав или напечатал норму/цену")
	var expected := PackedStringArray(["Обычный лаваш", "Курица", "Свежий огурец", "Морковь", "Базовый соус"])
	_expect(details.text.split("\n").slice(3, 8) == expected, "Порядок продуктов на крупном чеке неверен")
	_expect(receipt._papers[0].text.split("\n").slice(2, 7) == expected, "Бумажный чек показывает другой порядок продуктов")
	_expect(shift.orders.board_order(&"board_1") == &"1" and receipt.find_child("Board1", true, false) == null,
		"Заказ требует ручного назначения доски")
	var label: Label3D = shift.get_node("World/Kitchen/Stations/Board1/Label")
	_expect(label.text.contains("№1") and not label.text.contains("Курица"), "Доска должна показывать только номер")
	await _capture("bound")
	await _click(receipt.get_node("Modal/CenterContainer/Content/Close"))
	_expect(not receipt.is_open() and details.text.is_empty(), "Состав остался после закрытия")
	_expect(not shift.interaction.gesture_active and _world_presses == 0, "Клики чека прошли в мир")
	await _capture("closed")
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	for id: StringName in [&"3", &"4"]:
		shift.orders.create_order(id, catalog, &"large", [&"cheese_lavash", &"mystery_filling", &"garlic_sauce", &"carrot", &"fries", &"cucumber", &"pickled_cucumber"], &"crispy")
	_expect(receipt._papers.size() == 2 and receipt._papers[0].text.contains("Курица")
		and receipt._papers[0].text.contains("На доске 1") and receipt._papers[1].text.contains("№2"),
		"Рейка не показывает ровно два текущих заказа")
	shift._camera_rig.select_view(&"overview")
	await process_frame
	_expect(receipt._papers[0].is_visible_in_tree() and receipt._papers[1].is_visible_in_tree()
		and receipt._papers[0].text.contains("Курица") and RegEx.create_from_string("[0-9₽]").search(receipt._papers[0].text.replace("№1", "").replace("доске 1", "")) == null,
		"Физические чеки пропали в ракурсе сборки")
	_expect(not receipt.has_node("AssemblyReceipts") and not receipt.is_open(), "Чек сам открылся поверх кухни")
	if "--capture-order-rack" in OS.get_cmdline_user_args():
		receipt.refresh()
		await process_frame
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png("user://order-rack.png") == OK, "Кадр сборки не записан")
	shift.session.start_shift()
	await _click(receipt.get_node("ReceiptButton"))
	shift.session.advance(2.0)
	_expect(shift.session.shift_elapsed_seconds == 2.0, "Чек остановил время")
	shift.session.pause()
	_expect(not receipt.is_open() and details.text.is_empty(), "Чек остался поверх паузы")
	shift.session.resume()
	_expect(shift.preparation.model.place_lavash(&"board_1", &"plain_lavash"), "Нельзя начать автоматический заказ")
	var used: EconomyService.Result = shift.inventory.consume(&"test:used", &"chicken", 25.0)
	_expect(used.is_ok(), "Не подготовлены расходы начатого блюда")
	var expenses: float = shift.economy.expenses
	var entries: int = shift.economy.entries().size()
	await _click(receipt.get_node("ReceiptButton"))
	await _click(receipt.get_node("Modal/CenterContainer/Content/Cancel"))
	_expect(shift.orders.snapshot(&"1").state == "cancelled" and shift.orders.snapshot(&"1").rating == 0.0, "Отмена UI не записана")
	_expect(shift.economy.revenue == 0.0 and shift.economy.expenses == expenses and shift.economy.entries().size() == entries, "Отмена изменила финансы")
	_expect(shift.orders.board_order(&"board_1") == &"1" and label.text.contains("отменена"), "Отмена убрала заготовку")
	_expect(receipt._papers[0].text.begins_with("№2") and receipt._papers[1].text.begins_with("№3"),
		"Отменённый чек остался на рейке")
	_expect(shift.fulfillment.discard(&"1") and shift.orders.board_order(&"board_1") == &"3",
		"Выбрасывание заготовки не передало доску следующему заказу")
	await _capture("cancelled")
	_expect(not receipt.is_open() and details.text.is_empty() and _world_presses == 0, "Отменённый чек остался открыт или пропустил клик")
	await _settle()
	_expect(receipt._papers[1].text.contains("Таинственная начинка") and receipt._papers[1].text.contains("Корочка:"),
		"Длинный чек потерял название продукта или поджарку")
	var long_expected := PackedStringArray(["Сырный лаваш", "Таинственная начинка", "Морковь", "Картофель фри",
		"Свежий огурец", "Солёный огурец", "Чесночный соус"])
	_expect(receipt._papers[1].text.split("\n").slice(2, 9) == long_expected, "На бумажном чеке соус не замыкает список или изменился порядок добавок")
	await _click(receipt.get_node("ReceiptButton3"))
	_expect(details.text.split("\n").slice(3, 10) == long_expected, "Увеличенный чек поменял порядок добавок или соуса")
	await _click(receipt.get_node("Modal/CenterContainer/Content/Close"))
	_expect_print_fits(rack, 0)
	_expect_print_fits(rack, 1)
	if "--capture-order-rack" in OS.get_cmdline_user_args():
		shift._camera_rig.select_view(&"orders")
		await process_frame
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png("user://order-rack-close.png") == OK, "Крупный план чеков не записан")
	shift.session.advance(600.0)
	_expect(shift.session.phase == ShiftSession.Phase.REPORT, "Не достигнута граница смены")
	receipt.open_receipt()
	_expect(not receipt.is_open(), "В отчёте можно открыть чек")
	paused = false
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Повторный вход не выполнен")
	await _settle()
	shift = current_scene as ShiftController
	_expect(shift.orders.snapshot(&"1").state == "active" and shift.orders.board_order(&"board_1") == &"1" and shift.economy.expenses == 0.0, "Смена сохранила старый заказ/расход")
	await _capture("receipt")


func _expect_print_fits(rack: Node3D, slot: int) -> void:
	var paper: MeshInstance3D = rack.get_node("Paper%d" % slot)
	var clip: MeshInstance3D = rack.get_node("Clip%d" % slot)
	var printout: Label3D = paper.get_node("OrderPrint")
	var sheet := paper.get_aabb()
	var ink: AABB = printout.transform * printout.get_aabb()
	var clip_bounds: AABB = (paper.transform.affine_inverse() * clip.transform) * clip.get_aabb()
	var margin: float = OrderReceipt.PAPER_MARGIN - 0.005
	_expect(ink.size.x > 0.0 and ink.size.y > 0.0, "На листке нет печати")
	_expect(ink.position.x >= sheet.position.x + margin and ink.end.x <= sheet.end.x - margin,
		"Текст чека №%d выходит за левый или правый край" % slot)
	_expect(ink.position.y >= sheet.position.y + margin and ink.end.y <= clip_bounds.position.y - OrderReceipt.CLIP_GAP + 0.005,
		"Текст чека №%d заходит под зажим или за низ листка" % slot)


func _capture(id: String) -> void:
	# Реальный рендер — только при отдельном запуске под X11.
	if "--capture" in OS.get_cmdline_user_args():
		if id == "receipt":
			(current_scene as ShiftController).receipt.open_receipt()
		await process_frame
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t08/%s.png" % id) == OK, "Снимок не записан")


func _click(button: Button) -> void:
	_expect(button.is_visible_in_tree() and not button.disabled, "Кнопка недоступна: %s" % button.name)
	var point: Vector2 = button.get_global_rect().get_center()
	_expect(root.get_visible_rect().has_point(point), "Кнопка за пределами окна")
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event, true)
	await _settle()


func _settle() -> void:
	await process_frame
	await physics_frame
	await process_frame


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
