extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	_test_slots()
	await _test_mouse_carry()
	await _test_open_dish_shake()
	if _failures == 0:
		print("PASS: захват, перенос и занятость мест (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_slots() -> void:
	var f := _ready_fixture()
	f.model.apply_meat(&"meat", &"board_1", Vector2(0.5, 0.5), 3.0)
	var flow := OrderFulfillmentService.new(f.orders, f.model, f.economy, _catalog)
	var id: StringName = flow.dish(&"1").id
	_expect(flow.pickup(&"1") and flow.at_slot(&"board_1").is_empty(), "Захват не освободил доску")
	_expect(not f.model.place_lavash(&"board_1", &"plain_lavash") and flow.all_dishes().size() == 1, "Чек создал второе блюдо, пока первое в руках")
	_expect(not flow.pickup(&"1") and flow.all_dishes().size() == 1, "Повторный захват дублировал блюдо")
	_expect(not flow.drop(&"grill_1") and flow.held_order == &"1", "Несвёрнутое блюдо положено на гриль/потеряно")
	_expect(flow.drop(&"board_2") and f.orders.board_order(&"board_2") == &"1", "Перенос на пустую доску с заказом недоступен")
	_expect(f.orders.board_order(&"board_1") == &"2", "Заказ без заготовки не занял освободившуюся доску")
	_expect(f.model.draft(&"board_1").is_empty() and f.model.draft(&"board_2").id == id, "Перенос между досками создал новую модель")
	_expect(Folding.complete(flow, &"1"), "После переноса нельзя свернуть блюдо")
	_expect(Carrying.move(flow, &"1", &"grill_1"), "Перенос на первый гриль")
	# Новое блюдо на той же исходной доске имеет отдельный ID/владельца.
	f.model.place_lavash(&"board_1", &"plain_lavash")
	Folding.complete(flow, &"2")
	_expect(flow.all_dishes().size() == 2, "Повторное использование доски потеряло первое блюдо")
	_expect(flow.pickup(&"2") and not flow.drop(&"grill_1") and flow.held_order == &"2", "Занятый гриль принял второе блюдо")
	_expect(flow.drop(&"grill_2") and flow.at_slot(&"grill_1").order_id == &"1" and flow.at_slot(&"grill_2").order_id == &"2", "Слоты не различаются")
	flow.advance(20.0, flow.elapsed + 20.0)
	_expect(flow.dish(&"1").readiness == DishModel.Readiness.COOKED and flow.dish(&"2").readiness == DishModel.Readiness.COOKED, "Время не связано с обоими местами")
	_expect(Carrying.move(flow, &"1", &"delivery_1"), "Перенос на поднос")
	_expect(flow.pickup(&"2") and not flow.drop(&"delivery_1") and flow.held_order == &"2", "Поднос принял второе блюдо")
	_expect(flow.drop(&"delivery_2"), "Второй поднос недоступен")
	_expect(flow.dish(&"1").id == id and flow.dish(&"1").actual[&"chicken"] == 100.0 and f.economy.expenses == 51.0, "Перенос поменял ID/состав/расходы")
	var snapshot: Array[Dictionary] = flow.all_dishes()
	snapshot[0].location_id = &"board_1"
	_expect(flow.at_slot(&"board_1").is_empty(), "Снимок изменил занятость")
	_expect(flow.serve(&"1") and not flow.serve(&"1") and f.economy.revenue == 192.0, "После переноса нарушена однократная оплата")
	_expect(flow.pickup(&"2") and flow.discard(&"2") and flow.held_order.is_empty(), "Выбрасывание из рук сохранило призрак")
	_expect(flow.all_dishes().is_empty(), "После выдачи/выбрасывания осталось блюдо")
	var cooling := _ready_fixture()
	var cooled := OrderFulfillmentService.new(cooling.orders, cooling.model, cooling.economy, _catalog)
	Folding.complete(cooled, &"1")
	Carrying.move(cooled, &"1", &"grill_1")
	cooled.advance(20.0, cooled.elapsed + 20.0)
	Carrying.move(cooled, &"1", &"board_2")
	cooled.advance(40.0, cooled.elapsed + 40.0)
	_expect(cooled.dish(&"1").seconds_since_removed == 40.0 and not cooled.unfold(&"1"), "Перенос на доску остановил остывание/разрешил разворот после нагрева")


func _test_mouse_carry() -> void:
	await _open_working_scene()
	_send_button(_board_point(Vector2(0.5, 0.5)), true)
	_shift.session.advance(3.0)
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
	await _click_dish_at(&"board_1")
	_expect(_shift.fulfillment.held_order == &"1" and rig.current_view == &"overview", "Захват не перевёл камеру в общий вид")
	_expect(view.get_parent() == _shift.get_node("World/CarriedDish") and view.get_instance_id() == instance, "В руках создана копия визуального узла")
	var before: Vector3 = view.global_position
	_motion(rig.camera.unproject_position(Vector3(0.0, 1.7, 1.55)))
	await _settle()
	_expect(not view.global_position.is_equal_approx(before), "Блюдо не следует за мышью")
	await _capture_carry("held")
	await _click(_shift.receipt.get_node("ReceiptButton"))
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	_expect(_shift.fulfillment.held_order == &"1", "UI отпустил блюдо")
	_shift.session.pause()
	_expect(_shift.fulfillment.held_order == &"1" and not view.is_visible_in_tree(), "Пауза потеряла/не скрыла предмет")
	_shift.session.resume()
	# Второй заказ появился вместе со сменой и уже закреплён за второй доской.
	_shift.preparation.model.place_lavash(&"board_2", &"plain_lavash")
	_shift.preparation.sync_views()
	await _click_slot(&"board_2")
	_expect(_shift.fulfillment.held_order == &"1" and _shift.fulfillment.all_dishes().size() == 2, "Занятая доска приняла второе блюдо")
	await _click_slot(&"grill_1")
	_expect(_shift.fulfillment.held_order.is_empty() and _shift.fulfillment.dish(&"1").location_id == &"grill_1", "Второй клик не поставил блюдо на гриль")
	_expect(view.get_parent() == _shift.get_node("World/Kitchen/Stations/Grill1") and view.get_instance_id() == instance, "Гриль получил другой визуальный узел")
	await _capture_carry("grill")
	_shift.session.advance(20.0)
	await _click_dish_at(&"grill_1")
	_expect((view.get_node("OrderNumber") as Label3D).text == "№1", "При переносе потерян номер")
	await _click_slot(&"delivery_1")
	_expect(_shift.fulfillment.dish(&"1").is_empty() and _shift.orders.snapshot(&"1").state == "served" and _shift.economy.expenses == 51.0, "Перенос на поднос изменил деньги/состояние")
	_expect(not is_instance_valid(view), "Выданное блюдо осталось в сцене")
	await _capture_carry("delivery")



func _test_open_dish_shake() -> void:
	await _open_working_scene()
	var model: PreparationService = _shift.preparation.model
	model.apply_meat(&"test:shake", &"board_1", Vector2(0.5, 0.5), 3.0)
	var expenses: float = _shift.economy.expenses
	_expect(_shift.fulfillment.pickup(&"1"), "Не удалось взять открытую заготовку")
	_shift.preparation.sync_views()
	_shift._camera_rig.select_view(&"overview")
	_shift._camera_rig.set_cursor_look_enabled(false)
	_shift.carry.set_process(false)
	var camera: Camera3D = _shift._camera_rig.camera
	_motion(camera.unproject_position(Vector3(0.0, 1.7, 1.16)))
	_shift.carry._process(0.0)
	_motion(camera.unproject_position(Vector3(0.18, 1.7, 1.16)))
	_shift.carry._process(0.20)
	_near(_shift.fulfillment.dish(&"1").meat_amount, 100.0, "Плавный перенос высыпал начинку")
	_motion(camera.unproject_position(Vector3(1.20, 1.7, 1.16)))
	_shift.carry._process(0.05)
	var shaken: Dictionary = _shift.fulfillment.dish(&"1")
	_expect(shaken.meat_amount < 90.0 and shaken.waste_amount > 10.0 and model.dirt.has_residue,
		"Резкий перенос не разбросал начинку")
	_near(shaken.meat_amount + shaken.waste_amount, 100.0, "При встряхивании потерян учёт начинки")
	_near(_shift.economy.expenses, expenses, "Встряхивание повторно списало продукты")
	_expect(_shift.fulfillment.drop(&"board_1"), "Не удалось вернуть заготовку на доску")
	_expect(Folding.complete(_shift.fulfillment, &"1") and _shift.fulfillment.pickup(&"1"), "Не удалось свернуть заготовку")
	_expect(_shift.fulfillment.shake_held(0.5, Vector2.RIGHT).is_empty(), "Из свёрнутой шаурмы выпала начинка")


func _click_dish_at(slot: StringName) -> void:
	for node: Node in _shift.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == slot:
			var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
			var point: Vector2 = camera.unproject_position(node.to_global(Vector3(0, 0.22, 0)))
			_send_button(point, true)
			_send_button(point, false)
			await _settle()
			return


func _click_slot(slot: StringName) -> void:
	for node: Node in _shift.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == slot:
			var rig: KitchenCameraRig = _shift._camera_rig
			if rig.current_view == &"overview":
				preload("res://tests/support/kitchen_look_steps.gd").aim(rig, node.global_position)
			var point: Vector2 = rig.camera.unproject_position(node.global_position)
			_send_button(point, true)
			_send_button(point, false)
			await _settle()
			return


func _capture_carry(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t15"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t15/%s.png" % id) == OK, "Не записан кадр переноса")
