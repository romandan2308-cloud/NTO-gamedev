extends "res://tests/integration/tutorial_part1_test.gd"

func run() -> void:
	await part1()
	await lesson()
	kitchen.session.advance(200.0)
	kitchen._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	for source: StringName in [&"cucumber", &"basic_sauce"]:
		await ingredient(source)
		for index: int in range(20):
			var point: Vector2 = board_point(Vector2(0.25 + 0.1 * (index % 5), 0.25 + 0.15 * floorf(index / 5.0)))
			send(point, true)
			kitchen.session.advance(0.15 if source == &"cucumber" else 0.1)
			send(point, false)
	kitchen.observe()
	expect(kitchen.step == 8 and kitchen.explaining, "Овощи и соус мышью не завершили урок")
	await lesson()
	await click(kitchen.fulfillment_panel.get_node("DishButton"))
	await click(kitchen.fulfillment_panel._buttons[&"Fold"])
	var board: Node3D = kitchen.get_node("World/Kitchen/Stations/Board1")
	var camera: Camera3D = kitchen.get_node("World/Kitchen/CameraRig").camera
	# Неверный край должен оставить шаг/блюдо прежними и дать объяснение.
	tap(camera.unproject_position(board.get_node("Fold_right").global_position))
	expect(kitchen.fulfillment.dish(&"1").fold_step == 0 and kitchen.preparation._readout.text.contains("Следующий шаг"),
		"Неверный сгиб прошёл молча")
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		tap(camera.unproject_position(board.get_node("Fold_" + String(edge)).global_position))
		kitchen.session.advance(DishModel.GEOMETRY.fold_seconds)
	kitchen.observe()
	expect(kitchen.step == 9, "Реальные сгибы не завершили урок")
	await lesson()
	kitchen._camera_rig.select_view(&"grill")
	await process_frame
	await process_frame
	await click(kitchen.grill._choices[0])
	var popup: PopupMenu = kitchen.grill._choices[0].get_popup()
	motion(Vector2(popup.position) + Vector2(20, 12))
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = Vector2(popup.position) + Vector2(20, 12)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	await settle()
	expect(kitchen._mode_chosen, "Режим не выбран мышью до укладки")
	if not kitchen._mode_chosen:
		await AudioTestCleanup.finish(self,1)
		return
	kitchen._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	tap(board_point(Vector2(0.5, 0.5)))
	await settle()
	expect(kitchen.fulfillment.held_order == &"1" and kitchen._camera_rig.current_view == &"overview", "Захват не переводит в общий вид")
	await ingredient(&"grill_1", false)
	kitchen.observe()
	expect(kitchen.step == 10 and kitchen.fulfillment.dish(&"1").location_id == &"grill_1", "Перенос на гриль не завершил урок")
	await lesson()
	kitchen.session.advance(20.0)
	await ingredient(&"grill_1", false)
	kitchen.observe()
	expect(kitchen.step == 11 and kitchen.fulfillment.held_order == &"1", "Снятие готового блюда не завершает урок")
	await lesson()
	await ingredient(&"delivery_1", false)
	kitchen._camera_rig.select_view(&"delivery")
	await process_frame
	await process_frame
	await ingredient(&"cash_register", false)
	expect(kitchen.fulfillment_panel.is_open(), "Касса недоступна мышью")
	await click(kitchen.fulfillment_panel._numbers.get_node("Number1"))
	await click(kitchen.fulfillment_panel._buttons[&"Serve"])
	kitchen.observe()
	expect(kitchen.step == 11 and kitchen.fulfillment_panel.is_open() and kitchen.fulfillment_panel._feedback.text.contains("Довольство"), "Отзыв скрыт до прочтения")
	var raw_decimal := RegEx.create_from_string("[.,][0-9]{3,}")
	expect(raw_decimal.search(kitchen.fulfillment_panel._feedback.text) == null, "В отзыве виден хвост дробного числа")
	expect(kitchen.fulfillment.result(&"1").penalties.get(&"waiting", 0.0) == 0.0, "Учебный заказ штрафуется ожиданием")
	await click(kitchen.fulfillment_panel._modal.find_child("Close", true, false))
	kitchen.observe()
	expect(kitchen.step == 12 and kitchen.explaining and paused, "Закрытие отзыва не открывает старт смены")
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t32"))
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("res://docs/test_reports/t32/ready.png") == OK, "Нет кадра завершения обучения")
	await click(kitchen._continue)
	var shift := current_scene as ShiftController
	shift.set_process(false)
	expect(not shift.tutorial_mode and shift.session.phase == ShiftSession.Phase.READY and not paused, "Нет перехода в обычную подготовку")
	expect(shift.orders.snapshots().is_empty() and shift.economy.entries().is_empty() and shift.fulfillment.all_dishes().is_empty() and not shift.preparation.model.dirt.has_residue, "Учебные ресурсы попали в смену")
	shift.session.advance(600.0)
	expect(shift.session.shift_elapsed_seconds == 0.0 and shift.inventory.stock(&"chicken").remaining == 700.0, "Смена/расходы начались до подтверждения")
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	shift.session.advance(shift.queue.rules.approach_seconds)
	expect(shift.queue.active().size() == 1 and shift.orders.snapshot(&"1").state == "active", "Чистая смена не стартовала")
	# Отдельно испортим блюдо на контрольной точке и восстановим тот же урок.
	TutorialController.checkpoint = 10
	change_scene_to_file("res://game/tutorial/tutorial.tscn")
	await settle()
	kitchen = current_scene as TutorialController
	kitchen.set_process(false)
	await lesson()
	kitchen.session.advance(40.0)
	kitchen.observe()
	expect(kitchen._failed and kitchen.explaining and paused, "Подгорание не объяснено")
	await click(kitchen._continue)
	kitchen = current_scene as TutorialController
	kitchen.set_process(false)
	expect(kitchen.step == 10 and not kitchen._failed and kitchen.fulfillment.dish(&"1").heat == 0.0 and kitchen.fulfillment.all_dishes().size() == 1, "Повтор испорченного урока не восстановил гриль/ресурсы")
	TutorialController.checkpoint = 1
	if failures == 0: print("PASS: полное обучение и чистая смена (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
