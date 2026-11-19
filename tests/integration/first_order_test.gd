extends SceneTree

const Carrying = preload("res://tests/support/carry_steps.gd")
const Folding = preload("res://tests/support/folding_steps.gd")

const IDS: Array[StringName] = [&"chicken", &"plain_lavash", &"cucumber", &"carrot", &"basic_sauce"]

class Fixture extends RefCounted:
	var orders := OrderService.new()
	var economy := EconomyService.new()
	var inventory: InventoryService
	var preparation: PreparationService
	var flow: OrderFulfillmentService
	var elapsed: float = 0.0


	func _init(catalog: GameDataCatalog) -> void:
		inventory = InventoryService.create(catalog, economy).inventory
		orders.create_order(&"1", catalog, &"medium", IDS)
		preparation = PreparationService.new(orders, inventory, catalog)
		flow = OrderFulfillmentService.new(orders, preparation, economy, catalog)


	func tick(seconds: float) -> void:
		elapsed = maxf(elapsed, flow.elapsed) + seconds
		flow.advance(seconds, elapsed)


	func prepare(seconds: float = 3.0, lavash: StringName = &"plain_lavash") -> void:
		preparation.place_lavash(&"board_1", lavash)
		preparation.apply_meat(StringName("meat:%s" % str(elapsed)), &"board_1", Vector2(0.5, 0.5), seconds)
		tick(seconds)


	func deliver(heat: float = 20.0) -> void:
		Folding.complete(flow, &"1")
		Carrying.move(flow, &"1", &"grill_1")
		if heat > 0.0:
			tick(heat)
		Carrying.move(flow, &"1", &"delivery_1")


var _checks: int = 0
var _failures: int = 0
var _catalog: GameDataCatalog
var _shift: ShiftController
var _world_presses: int = 0
var _ui_completed: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void:
		push_error("Проверка первого заказа не завершилась за 25 секунд")
		await AudioTestCleanup.finish(self,1))
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() == "headless":
		push_error("Для снимков первого заказа нужен реальный рендерер")
		await AudioTestCleanup.finish(self,1)
		return
	_catalog = GameDataCatalog.load_checked().catalog
	_test_model_cycle()
	_test_actual_mistakes()
	_test_discard_cancel_and_slots()
	await _test_ui()
	_expect(_ui_completed, "UI-сценарий не дошёл до проверки новой смены")
	if _failures == 0:
		print("PASS: первый заказ от сборки до выдачи (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_model_cycle() -> void:
	var f := Fixture.new(_catalog)
	_expect(not Folding.complete(f.flow, &"1") and not f.flow.serve(&"1") and f.economy.entries().is_empty(), "Пустой заказ получил блюдо или оплату")
	f.prepare()
	var id: StringName = f.flow.dish(&"1").id
	_expect(Folding.complete(f.flow, &"1") and not Folding.complete(f.flow, &"1"), "Сгиб не защищён от повтора")
	_expect(f.preparation.apply_meat(&"after-fold", &"board_1", Vector2(0.5, 0.5), 3.0) == 0.0, "Свёрнутое блюдо принимает продукты")
	_expect(not f.flow.drop(&"delivery_1") and not f.flow.serve(&"1"), "Выдача обошла расположение блюда")
	_expect(Carrying.move(f.flow, &"1", &"grill_1") and f.preparation.draft(&"board_1").is_empty(), "На гриле создана копия вместо переноса")
	_expect(f.flow.dish(&"1").id == id and f.flow.dish(&"1").location_id == &"grill_1", "Перенос потерял идентичность блюда")
	f.tick(20.0)
	f.flow.advance(20.0, f.elapsed)
	_expect(f.flow.dish(&"1").heat_seconds == 20.0 and f.flow.dish(&"1").readiness == DishModel.Readiness.COOKED, "Повтор шага времени изменил нагрев")
	_expect(Carrying.move(f.flow, &"1", &"delivery_1") and f.flow.dish(&"1").actual[&"chicken"] == 100.0, "Перенос на выдачу потерял реальный состав")
	_expect(f.flow.serve(&"1"), "Первый заказ не выдаётся")
	_expect(f.orders.snapshot(&"1").state == "served" and f.orders.snapshot(&"1").rating == 60.0, "Оценка не сохранена в выданном заказе")
	_expect(f.economy.revenue == 192.0 and f.economy.expenses == 43.0 and f.economy.profit == 149.0, "Цена, реальные расходы или прибыль неверны")
	_expect(f.economy.entries().size() == 3 and f.orders.board_order(&"board_1").is_empty() and f.flow.dish(&"1").is_empty(), "Перенос создал расход или выдача не освободила блюдо/доску")
	_expect(not f.flow.serve(&"1") and not f.orders.cancel(&"1") and f.economy.revenue == 192.0, "Повтор или отмена выданного заказа изменили оплату")
	var result: Dictionary = f.flow.result(&"1")
	_expect(result.actual.size() == 2 and result.penalties[&"composition"] == 30.0 and result.penalties[&"folding"] == 10.0 and not result.success, "Недоступные продукты подставлены вместо реального состава")
	result.actual[&"chicken"] = 999.0
	result.reasons.clear()
	_expect(f.flow.result(&"1").actual[&"chicken"] == 100.0 and not f.flow.result(&"1").reasons.is_empty(), "Публичный результат изменил оценку")
	_expect(not f.flow.serve(&"missing") and not f.orders.complete(&"missing", 70.0), "Неизвестный заказ оплачен")


func _test_actual_mistakes() -> void:
	var overdose := Fixture.new(_catalog)
	overdose.prepare(3.9)
	overdose.deliver()
	_expect(overdose.flow.serve(&"1") and overdose.flow.result(&"1").score == 55 and overdose.flow.result(&"1").penalties[&"quantity"] > 0.0, "Избыточная курица не повлияла на отзыв")
	_near(overdose.economy.expenses, 53.5, "Оценка использует фиктивный расход вместо факта")
	_expect(overdose.economy.revenue == 192.0, "Качество изменило фиксированную цену")
	var wrong_sheet := Fixture.new(_catalog)
	wrong_sheet.prepare(3.0, &"cheese_lavash")
	wrong_sheet.deliver()
	_expect(wrong_sheet.flow.serve(&"1") and wrong_sheet.flow.result(&"1").score == 50 and wrong_sheet.economy.expenses == 49.0, "Неверный лаваш не учтён в составе/расходе")
	var raw := Fixture.new(_catalog)
	raw.prepare()
	raw.deliver(0.0)
	_expect(raw.flow.serve(&"1") and raw.flow.result(&"1").score == 30 and raw.flow.result(&"1").penalties[&"heat"] == 30.0, "Раннее снятие не снижает оценку")
	var cold := Fixture.new(_catalog)
	cold.prepare()
	cold.deliver()
	_expect(not Carrying.move(cold.flow, &"1", &"grill_1") and cold.flow.held_order == &"1", "Готовое блюдо повторно нагревается")
	_expect(cold.flow.drop(&"delivery_1"), "После отказа блюдо не осталось доступным для размещения")
	cold.tick(60.0)
	_expect(cold.flow.serve(&"1") and cold.flow.result(&"1").penalties[&"cooling"] == 20.0, "Остывание не связано с реальным временем после снятия")
	var late := Fixture.new(_catalog)
	late.prepare()
	late.tick(100.0)
	late.deliver()
	_expect(late.flow.serve(&"1") and late.flow.result(&"1").score == 30, "Исчерпание терпения не ограничило результат")
	var interrupted := Fixture.new(_catalog)
	interrupted.prepare()
	interrupted.deliver(5.0)
	_expect(Carrying.move(interrupted.flow, &"1", &"grill_1"), "Недоготовленное блюдо нельзя вернуть на гриль")
	interrupted.tick(15.0)
	_expect(interrupted.flow.dish(&"1").heat_seconds == 20.0, "При возврате сбросился накопленный нагрев")


func _test_discard_cancel_and_slots() -> void:
	var f := Fixture.new(_catalog)
	f.prepare()
	var original_id: StringName = f.flow.dish(&"1").id
	Folding.complete(f.flow, &"1")
	Carrying.move(f.flow, &"1", &"grill_1")
	f.tick(35.0)
	_expect(f.flow.dish(&"1").readiness == DishModel.Readiness.BURNT and not f.flow.drop(&"delivery_1") and not f.flow.serve(&"1"), "Подгоревшее блюдо оплачено")
	_expect(f.flow.discard(&"1") and f.economy.expenses == 43.0 and f.economy.revenue == 0.0, "Выбрасывание вернуло расходы")
	_expect(f.orders.board_order(&"board_1") == &"1", "После отходов нельзя повторить заказ")
	f.prepare()
	_expect(f.flow.dish(&"1").id != original_id and f.economy.expenses == 86.0 and f.inventory.stock(&"chicken").remaining == 500.0, "Повторная попытка бесплатна или вернула продукты")
	f.deliver()
	_expect(f.flow.serve(&"1") and f.economy.profit == 106.0, "Выдача повторной попытки неверно учитывает отходы")
	var cancelled := Fixture.new(_catalog)
	cancelled.prepare()
	cancelled.deliver()
	cancelled.orders.cancel(&"1")
	_expect(not cancelled.flow.serve(&"1") and not cancelled.orders.complete(&"1", 100.0) and not cancelled.flow.dish(&"1").is_empty(), "Отмена не блокирует выдачу или уничтожила блюдо")
	_expect(cancelled.flow.discard(&"1") and cancelled.orders.snapshot(&"1").state == "cancelled" and cancelled.economy.expenses == 43.0 and cancelled.economy.revenue == 0.0, "Уничтожение отменённого блюда изменило деньги/статус")
	var slots := Fixture.new(_catalog)
	slots.prepare()
	Folding.complete(slots.flow, &"1")
	Carrying.move(slots.flow, &"1", &"grill_1")
	slots.orders.create_order(&"2", _catalog, &"medium", IDS)
	slots.preparation.place_lavash(&"board_1", &"plain_lavash")
	Folding.complete(slots.flow, &"2")
	_expect(not Carrying.move(slots.flow, &"2", &"grill_1") and slots.flow.dish(&"2").location_id == &"held", "Один слот принял два блюда")
	slots.flow.drop(&"board_2")
	Carrying.move(slots.flow, &"1", &"delivery_1")
	_expect(Carrying.move(slots.flow, &"2", &"grill_1") and not Carrying.move(slots.flow, &"2", &"delivery_1"), "Занятый поднос принял второе блюдо")
	var snap: Dictionary = slots.flow.dish(&"2")
	snap.location_id = &"delivery_1"
	_expect(slots.flow.dish(&"2").location_id == &"held", "Снимок изменил расположение")
	# Новому заказу нельзя присвоить уже начатую заготовку.
	var stale := Fixture.new(_catalog)
	stale.prepare()
	stale.orders.create_order(&"2", _catalog, &"medium", IDS)
	_expect(stale.flow.dish(&"2").is_empty() and not Folding.complete(stale.flow, &"2") and stale.economy.revenue == 0.0, "Автоназначение присвоило чужое блюдо")


func _test_ui() -> void:
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Сцена не открылась")
	await _settle()
	_shift = current_scene as ShiftController
	_shift.set_process(false)
	_shift.interaction.world_pressed.connect(func(_area: KitchenFocusArea, _point: Vector3) -> void: _world_presses += 1)
	_shift._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	await _click(_shift.receipt.get_node("ReceiptButton"))
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	await _click(_shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	await _select(&"plain_lavash")
	var board: Node3D = _shift.get_node("World/Kitchen/Stations/Board1")
	var rig: KitchenCameraRig = _shift.get_node("World/Kitchen/CameraRig")
	var point: Vector2 = rig.camera.unproject_position(board.to_global(Vector3(0, 0.064, 0)))
	_send(point, true)
	_send(point, false)
	await _select(&"chicken")
	_send(point, true)
	_shift.session.advance(3.0)
	_send(point, false)
	_expect(_shift.preparation.model.draft(&"board_1").meat_amount == 100.0 and _shift.economy.expenses == 43.0, "UI не подготовил реальное блюдо")
	var view: DraftView = board.get_node("DraftView")
	var view_id: int = view.get_instance_id()
	var world_before: int = _world_presses
	await _open_panel()
	await _click(_button("Fold"))
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		var area: Node3D = board.get_node("Fold_" + String(edge))
		var edge_point: Vector2 = rig.camera.unproject_position(area.global_position)
		_send(edge_point, true)
		_send(edge_point, false)
		_shift.session.advance(DishModel.GEOMETRY.fold_seconds)
		await _settle()
	world_before = _world_presses
	_expect((view.get_node("Rolled") as Node3D).visible, "Сгиб не отображён")
	await _capture("folded")
	await _transport(&"board_1", &"grill_1")
	_shift._camera_rig.select_view(&"grill")
	await process_frame
	await process_frame
	_expect(view.get_parent() == _shift.get_node("World/Kitchen/Stations/Grill1") and view.get_instance_id() == view_id, "Визуальный перенос пересоздал/потерял блюдо")
	_shift.session.advance(10.0)
	_expect(not (_shift.get_node("Overlay/PreparationStatus/Tools/Readout") as Label).text.contains("Нагрев:"), "Технический нагрев виден вне гриля")
	await _open_panel()
	_shift.session.pause()
	_expect(not _shift.fulfillment_panel.is_open(), "Пауза не закрыла панель блюда")
	_shift.session.advance(100.0)
	_expect(_shift.fulfillment.dish(&"1").heat_seconds == 10.0, "Гриль работал на паузе")
	await _settle() # Показанный контейнер паузы должен завершить раскладку кнопок.
	await _click(_shift.get_node("Overlay/PauseScreen/Center/Buttons/ResumeButton"))
	_shift.session.advance(10.0)
	await _capture("grill")
	await _transport(&"grill_1", &"delivery_1")
	world_before = _world_presses
	_shift._camera_rig.select_view(&"delivery")
	await process_frame
	await process_frame
	_expect(view.get_parent() == _shift.get_node("World/Kitchen/Stations/Delivery1") and view.is_visible_in_tree(), "Блюдо не оказалось на подносе")
	await _capture("delivery")
	await _open_panel()
	_expect((_shift.fulfillment_panel.find_child("Feedback", true, false) as Label).text.is_empty(), "Оценка раскрывает состав до выдачи")
	var serve: Button = _button("Serve")
	var serve_point: Vector2 = serve.get_global_rect().get_center()
	await _click(serve)
	_send(serve_point, true)
	_send(serve_point, false)
	_expect(serve.disabled and not _shift.fulfillment.serve(&"1") and _shift.economy.revenue == 192.0, "Двойной клик/повтор API повторно оплатил заказ")
	_expect(_shift.economy.expenses == 43.0 and _shift.orders.snapshot(&"1").state == "served" and (not is_instance_valid(view) or not view.is_visible_in_tree()), "UI выдачи не завершил блюдо или повторно списал расход")
	_expect((_shift.get_node("Overlay/PreparationStatus/Tools/Readout") as Label).text.contains("Заказ №1 выдан"), "HUD не направляет к готовому отзыву")
	var text: String = (_shift.fulfillment_panel.find_child("Feedback", true, false) as Label).text
	_expect(text.contains("60") and text.contains("Свежий огурец") and text.contains("фактически 0"), "Отзыв не содержит фактических причин")
	var numbers: HBoxContainer = _shift.fulfillment_panel._numbers
	_expect(not numbers.get_node("Number1").visible and numbers.get_node("Number2").visible, "В кассе остался выданный номер")
	_expect(_world_presses == world_before, "Кнопки приготовления прошли в мир")
	await _capture("feedback")
	await _close_panel()
	await _click(_shift.receipt.get_node("ReceiptButton"))
	_expect((_shift.receipt.get_node("Modal/CenterContainer/Content/TextScroll/Details") as Label).text.contains("Выдан"), "Чек выданного заказа остался активным")
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	var register: Node3D = _shift.get_node("World/Kitchen/Stations/CashRegister")
	var register_point: Vector2 = rig.camera.unproject_position(register.global_position)
	_send(register_point, true)
	_send(register_point, false)
	await _settle()
	_expect(_shift.fulfillment_panel.is_open() and _shift.fulfillment_panel.order_id == &"2", "3D-касса открыла выданный чек вместо текущего")
	await _close_panel()
	_expect(_shift.orders.cancel(&"2"), "Не удалось освободить кассу для проверки пустого списка")
	_send(register_point, true)
	_send(register_point, false)
	await _settle()
	_expect(_shift.fulfillment_panel.is_open() and _shift.fulfillment_panel.order_id.is_empty()
		and _shift.fulfillment_panel._status.text == "Нет открытых заказов.", "Пустая касса показала закрытый заказ")
	await _close_panel()
	_shift.session.advance(600.0)
	_shift.fulfillment_panel.open_panel()
	_expect(not _shift.fulfillment_panel.is_open() and _shift.economy.revenue == 192.0, "REPORT разрешил действия блюда")
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Не выполнен новый вход")
	await _settle()
	var fresh := current_scene as ShiftController
	_expect(fresh.fulfillment.result(&"1").is_empty() and fresh.fulfillment.dish(&"1").is_empty() and fresh.economy.revenue == 0.0 and fresh.orders.snapshot(&"1").state == "active", "Новая смена унаследовала блюдо/оценку/оплату")
	_ui_completed = true


func _button(name: String) -> Button:
	return _shift.fulfillment_panel.find_child(name, true, false) as Button


func _open_panel() -> void:
	await _click(_shift.fulfillment_panel.get_node("DishButton"))


func _close_panel() -> void:
	await _click(_button("Close"))


func _select(id: StringName) -> void:
	for area: Node in _shift.get_node("World/Kitchen/Stations").get_children():
		if area is KitchenFocusArea and area.station_id == id:
			var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
			var point: Vector2 = camera.unproject_position(area.global_position)
			_send(point, true)
			_send(point, false)
			await _settle()
			_expect(_shift.interaction.selected_ingredient_id == id, "Контейнер не выбран")
			return
	_expect(false, "Контейнер отсутствует")


func _click(button: Button) -> void:
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "Кнопка недоступна")
	var point: Vector2 = button.get_global_rect().get_center()
	_expect(root.get_visible_rect().has_point(point), "Кнопка вышла за экран")
	_send(point, true)
	_send(point, false)
	await _settle()


func _send(point: Vector2, pressed: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(event, true)


func _settle() -> void:
	await process_frame
	await physics_frame
	await process_frame


func _capture(name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t11"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t11/%s.png" % name) == OK, "Не сохранён снимок %s" % name)


func _near(actual: float, expected: float, message: String) -> void:
	_expect(absf(actual - expected) < 1e-8, message)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _transport(source: StringName, target: StringName) -> void:
	for node: Node in _shift.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == source:
			# Целимся в само блюдо, выше коллизии станции.
			var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
			var point: Vector2 = camera.unproject_position(node.to_global(Vector3(0, 0.22, 0)))
			_send(point, true)
			_send(point, false)
			break
	await _settle()
	_expect(_shift.fulfillment.held_order == &"1", "Клик не захватил блюдо")
	for node: Node in _shift.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == target:
			var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
			var point: Vector2 = camera.unproject_position(node.global_position)
			_send(point, true)
			_send(point, false)
			break
	await _settle()
	_expect(_shift.fulfillment.held_order.is_empty(), "Клик не поместил блюдо")
