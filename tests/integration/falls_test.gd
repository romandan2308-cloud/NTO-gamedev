extends "res://tests/integration/carry_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void:
		push_error("Проверка падений не завершилась")
		await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	_test_fall_events()
	await _test_physics_and_pickup()
	await _test_open_sheet_impact()
	if _failures == 0:
		print("PASS: падения, подбор и защита от потери (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_fall_events() -> void:
	var f := _ready_fixture()
	f.model.apply_meat(&"meat", &"board_1", Vector2(0.5, 0.5), 4.5)
	var flow := OrderFulfillmentService.new(f.orders, f.model, f.economy, _catalog)
	Folding.complete(flow, &"1")
	var id: StringName = flow.dish(&"1").id
	_expect(not flow.release_held(Vector3.ZERO), "Отпущено блюдо, которого нет в руках")
	for sequence: int in range(1, 5):
		_expect(flow.pickup(&"1") and flow.release_held(Vector3(0, 1.7, 2.8)), "Новое падение не начинается после подбора")
		_expect(flow.held_order.is_empty() and flow.dish(&"1").location_id == &"falling", "Падающее блюдо осталось в руках/слоте")
		_expect(flow.register_fall(&"1", sequence), "Первое столкновение не зачтено")
		for bounce: int in range(10):
			_expect(not flow.register_fall(&"1", sequence), "Отскок дал ещё один штраф")
		_expect(not flow.register_fall(&"1", sequence - 1), "Старый контакт нового падения начислил штраф")
		_expect(flow.dish(&"1").falls == sequence, "Число падений неверно")
	_expect(flow.pickup(&"1") and flow.dish(&"1").id == id, "Подбор потерял ID")
	_expect(not flow.release_held(Vector3(NAN, 0, 0)) and flow.held_order == &"1", "Некорректная точка потеряла блюдо")
	_expect(flow.drop(&"board_2") and flow.unfold(&"1") and flow.dish(&"1").falls == 4, "Возврат/разворот снял падения")
	Folding.complete(flow, &"1")
	Carrying.move(flow, &"1", &"grill_1")
	flow.advance(20.0, flow.elapsed + 20.0)
	Carrying.move(flow, &"1", &"delivery_1")
	_expect(flow.serve(&"1") and flow.result(&"1").penalties[&"falls"] == 15.0, "Предел -15 не дошёл до выдачи")
	_expect(f.economy.expenses == 43.0 and f.economy.revenue == 192.0, "Падения изменили стоимость/выручку")


func _test_physics_and_pickup() -> void:
	await _open_working_scene()
	_send_button(_board_point(Vector2(0.5, 0.5)), true)
	_shift.session.advance(4.5)
	_send_button(_board_point(Vector2(0.5, 0.5)), false)
	await _click(_shift.fulfillment_panel.get_node("DishButton"))
	await _click(_shift.fulfillment_panel.find_child("Fold", true, false))
	var rig: KitchenCameraRig = _shift.get_node("World/Kitchen/CameraRig")
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		var area: Node3D = _shift.get_node("World/Kitchen/Stations/Board1/Fold_" + String(edge))
		var point: Vector2 = rig.camera.unproject_position(area.global_position)
		_send_button(point, true)
		_send_button(point, false)
		_shift.session.advance(0.45)
		await _settle()
	var view: DraftView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView")
	var instance: int = view.get_instance_id()
	var dish_id: StringName = _shift.fulfillment.dish(&"1").id
	await _click_dish_at(&"board_1")
	await _click(_shift.receipt.get_node("ReceiptButton"))
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	_expect(_shift.fulfillment.held_order == &"1", "UI вызвал физическое отпускание")
	# Настоящее мировое нажатие вне Area3D, не команда модели.
	var release_target := Vector3(0, 1.70, 1.91)
	var look_steps = preload("res://tests/support/kitchen_look_steps.gd")
	look_steps.aim(rig, release_target)
	var release_point: Vector2 = rig.camera.unproject_position(release_target)
	var navigation: Control = _shift.get_node("Overlay/Navigation")
	_expect(not navigation.get_global_rect().has_point(release_point), "Точка отпускания попала на панель ракурсов")
	_expect(_shift.interaction._pick(release_point).is_empty(), "Тест свободного падения попал в рабочую зону")
	_send_button(release_point, true)
	_send_button(release_point, false)
	await _settle()
	_expect(_shift.fulfillment.held_order.is_empty() and _shift.falls._bodies.has(dish_id), "Пустая область не отпустила физический предмет")
	if not _shift.falls._bodies.has(dish_id):
		return
	var body: FallingDishBody = _shift.falls._bodies[dish_id]
	_expect(view.get_parent() == body and view.get_instance_id() == instance, "Падение создало новую визуальную модель")
	var height: float = body.global_position.y
	_expect(height > 1.0 and FallingDishBody.RULES.reachable.has_point(body.global_position), "Физическое падение должно начинаться с высоты, без немедленного восстановления")
	for frame: int in range(6):
		await physics_frame
	_expect(body.global_position.y < height, "Нет настоящего физического падения")
	_shift.session.pause()
	await physics_frame
	var paused_position: Vector3 = body.global_position
	for frame: int in range(10):
		await physics_frame
	_expect(body.global_position.is_equal_approx(paused_position), "Физика падающего блюда не остановилась на паузе")
	_shift.session.resume()
	for frame: int in range(100):
		await physics_frame
	_expect(body.impact_notifications >= 1 and _shift.fulfillment.dish(&"1").falls == 1, "Физическое столкновение не зарегистрировано")
	_expect(_shift.fulfillment.dish(&"1").impact_bend == Vector2.ZERO and not _shift.preparation.model.dirt.has_residue,
		"Удар развернул готовый свёрток или выбросил из него начинку")
	var contacts: int = body.impact_notifications
	# Контролируемый физический отскок: ещё одно столкновение того же переноса.
	body.sleeping = false
	body.apply_central_impulse(Vector3(0, 1.5, 0))
	for frame: int in range(70):
		await physics_frame
	_expect(body.impact_notifications > contacts and _shift.fulfillment.dish(&"1").falls == 1, "Повторное столкновение удвоило штраф/не произошло")
	_expect(not _shift.has_node("Overlay/FloorButton") and rig.current_view == &"overview", "Падение требует отдельного ракурса пола")
	await _capture_floor("floor")
	body.global_position = Vector3(30, -5, 30)
	body.sleeping = false
	for frame: int in range(4):
		await physics_frame
	_expect(FallingDishBody.RULES.reachable.has_point(body.global_position) and is_equal_approx(body.global_position.z, FallingDishBody.RULES.recovery_position.z), "Объект вне области не возвращён на доступный пол")
	_expect(_shift.fulfillment.dish(&"1").falls == 1 and _shift.fulfillment.dish(&"1").id == dish_id and _shift.economy.expenses == 43.0, "Восстановление изменило ID, штраф или расходы")
	body.global_position = Vector3(0, 0.05, 0)
	body.sleeping = false
	for frame: int in range(4):
		await physics_frame
	_expect(is_equal_approx(body.global_position.z, FallingDishBody.RULES.recovery_position.z) and _shift.fulfillment.dish(&"1").falls == 1, "Блюдо под шкафом осталось недоступным/получило второй штраф")
	await _capture_floor("recovered")
	var pickup_target: Vector3 = body.global_position + Vector3(0, 0.18, 0)
	look_steps.aim(rig, pickup_target)
	var point: Vector2 = rig.camera.unproject_position(pickup_target)
	_send_button(point, true)
	_send_button(point, false)
	await _settle()
	_expect(_shift.fulfillment.held_order == &"1" and rig.current_view == &"overview", "Нельзя подобрать блюдо с пола")
	_expect(view.get_instance_id() == instance and view.get_parent() == _shift.get_node("World/CarriedDish"), "Подбор потерял визуальный узел")
	await _click_slot(&"board_2")
	_expect(_shift.fulfillment.dish(&"1").location_id == &"board_2" and _shift.fulfillment.dish(&"1").falls == 1, "Подобранное блюдо нельзя вернуть к обработке")
	_expect(_shift.fulfillment.unfold(&"1") and _shift.fulfillment.dish(&"1").falls == 1, "Исправление отменило штраф падения")
	_shift.preparation.sync_views()
	await _capture_floor("returned")


func _test_open_sheet_impact() -> void:
	await _open_working_scene()
	var flow: OrderFulfillmentService = _shift.fulfillment
	_shift.preparation.model.apply_meat(&"impact:meat", &"board_1", Vector2(0.52, 0.54), 4.5)
	_shift.preparation.model.apply_ingredient(&"impact:cucumber", &"board_1", &"cucumber", Vector2(0.39, 0.37), 2.0)
	var before: Dictionary = flow.dish(&"1")
	var expenses: float = _shift.economy.expenses
	_expect(flow.fold_edge(&"1", &"left"), "Не начался частичный сгиб")
	_shift.session.advance(DishModel.GEOMETRY.fold_seconds)
	_expect(flow.pickup(&"1") and flow.release_held(Vector3(0, 1.7, 1.98)), "Частично свёрнутый лаваш нельзя уронить")
	_shift.preparation.sync_views()
	var body: FallingDishBody = _shift.falls._bodies.get(before.id)
	if body == null:
		_expect(false, "Нет физического тела мягкого лаваша")
		return
	for frame: int in range(70):
		await physics_frame
		if flow.dish(&"1").falls == 1:
			break
	var landed: Dictionary = flow.dish(&"1")
	_expect(landed.impact_bend.length() > 0.2 and landed.fold_step == 1, "Удар углом не согнул лаваш или подменил ручной сгиб")
	var dirt: Dictionary = _shift.preparation.model.dirt.snapshot()
	var scattered: Dictionary = {}
	for key: Vector3i in dirt:
		_expect(key.y == SurfaceDirt.Surface.FLOOR, "Находясь под столом, кусочек приземлился на стол")
		for ingredient: StringName in dirt[key].amounts:
			scattered[ingredient] = scattered.get(ingredient, 0.0) + dirt[key].amounts[ingredient]
	for ingredient: StringName in [&"chicken", &"cucumber"]:
		var lost: float = scattered.get(ingredient, 0.0)
		_expect(lost > 0.0, "После удара на полу нет " + ingredient)
		_near(landed.actual.get(ingredient, 0.0) + lost, before.actual[ingredient], "Нарушен учёт рассыпанной начинки")
	_expect(flow.register_impact(&"1", landed.fall_sequence, Vector2.ONE, 5.0).is_empty(), "Повторный отскок высыпал начинку")
	_near(_shift.economy.expenses, expenses, "Удар повторно списал деньги")
	_shift.preparation.sync_views()
	await _capture_floor("soft-corner")
	_expect(flow.pickup(&"1") and flow.drop(&"board_1") and flow.unfold(&"1"), "Нельзя подобрать и расправить лаваш")
	var reopened: Dictionary = flow.dish(&"1")
	_expect(reopened.impact_bend == Vector2.ZERO and reopened.fold_step == 0 and reopened.actual == landed.actual,
		"Разворот не расправил лаваш или вернул рассыпанную начинку")


func _capture_floor(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t16"))
	_shift.preparation.sync_views()
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t16/%s.png" % id) == OK, "Кадр падения не записан")
