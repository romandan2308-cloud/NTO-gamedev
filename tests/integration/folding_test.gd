extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	var f := _ready_fixture()
	f.model.apply_meat(&"pile", &"board_1", Vector2(0.5, 0.5), 3.0)
	f.model.remove_filling(&"board_1", Vector2(0.5, 0.5), 10.0)
	f.model._dish(&"board_1").falls = 2 # Модельные последствия, без физики T16.
	var flow := OrderFulfillmentService.new(f.orders, f.model, f.economy, _catalog)
	_expect(not flow.fold_edge(&"1", &"right") and flow.dish(&"1").fold_step == 0, "Неверный порядок выполнил сгиб")
	_expect(flow.fold_edge(&"1", &"left"), "Первый край не принят")
	for index: int in range(50):
		_expect(not flow.fold_edge(&"1", &"left"), "Быстрый клик ускорил анимацию")
	flow.advance(0.225, 0.225)
	_near(flow.dish(&"1").fold_remaining, 0.225, "Половина сгиба")
	_expect(f.model.apply_meat(&"during", &"board_1", Vector2(0.5, 0.5), 1.0) == 0.0, "Начинка добавлена во время сгиба")
	flow.advance(0.225, 0.45)
	for edge: StringName in [&"right", &"bottom", &"roll"]:
		_expect(flow.fold_edge(&"1", edge), "Последовательность не выполняется")
		flow.advance(0.45, flow.elapsed + 0.45)
	_expect(flow.dish(&"1").untidy_fold and flow.dish(&"1").readiness == DishModel.Readiness.FOLDED, "Неаккуратный результат не зафиксирован")
	var id: StringName = flow.dish(&"1").id
	_expect(flow.unfold(&"1"), "Нет разворота до нагрева")
	_expect(flow.dish(&"1").id == id and flow.dish(&"1").waste_amount == 10.0 and flow.dish(&"1").falls == 2, "Разворот сбросил последствия/подменил блюдо")
	f.model.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.3, 0.5), 30.0)
	f.model.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.7, 0.5), 30.0)
	_expect(Folding.complete(flow, &"1") and not flow.dish(&"1").untidy_fold and f.economy.expenses == 43.0, "Исправление не сняло штраф/повторно оплатило лист")
	Carrying.move(flow, &"1", &"grill_1")
	flow.advance(0.1, flow.elapsed + 0.1)
	_expect(not flow.unfold(&"1"), "Разворот после начала нагрева")
	await _open_working_scene()
	_send_button(_board_point(Vector2(0.5, 0.5)), true)
	_shift.session.advance(3.0)
	_send_button(_board_point(Vector2(0.5, 0.5)), false)
	await _click(_shift.fulfillment_panel.get_node("DishButton"))
	await _click(_shift.fulfillment_panel.find_child("Fold", true, false))
	await _edge(&"right")
	_expect(_shift.fulfillment.dish(&"1").fold_remaining == 0.0, "UI неверного края выполнил сгиб")
	await _edge(&"left")
	_shift.session.advance(0.225)
	await _capture_fold("half")
	_shift.session.pause()
	_shift.session.advance(10.0)
	_near(_shift.fulfillment.dish(&"1").fold_remaining, 0.225, "Анимация идёт на паузе")
	_shift.session.resume()
	_shift.session.advance(0.225)
	for edge: StringName in [&"right", &"bottom", &"roll"]:
		await _edge(edge)
		_shift.session.advance(0.45)
	_expect(_shift.fulfillment.dish(&"1").readiness == DishModel.Readiness.FOLDED, "Клики по настоящим краям не свернули блюдо")
	await _capture_fold("folded")
	await _click(_shift.fulfillment_panel.get_node("DishButton"))
	await _click(_shift.fulfillment_panel.find_child("Unfold", true, false))
	await _click(_shift.fulfillment_panel.find_child("Close", true, false))
	_expect(_shift.fulfillment.dish(&"1").fold_step == 0 and _shift.fulfillment.dish(&"1").meat_amount == 100.0, "UI разворота потерял начинку")
	await _capture_fold("unfolded")
	if _failures == 0:
		print("PASS: последовательность сгибов и исправление (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _edge(id: StringName) -> void:
	var area: Node3D = _shift.get_node("World/Kitchen/Stations/Board1/Fold_" + String(id))
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	await _click_at_edge(camera.unproject_position(area.global_position))


func _click_at_edge(point: Vector2) -> void:
	_send_button(point, true)
	_send_button(point, false)
	await _settle()


func _capture_fold(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t14"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t14/%s.png" % id) == OK, "Не записан снимок сгиба")
