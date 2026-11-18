extends "res://tests/integration/menu_generation_test.gd"
var kitchen: TutorialController

func run() -> void:
	await part1()
	if failures == 0: print("PASS: обучение кухня и уборка (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)

func part1() -> void:
	TutorialController.checkpoint = 1
	change_scene_to_file("res://game/tutorial/tutorial.tscn")
	await settle()
	kitchen = current_scene as TutorialController
	kitchen.set_process(false)
	expect(kitchen.step == 1 and kitchen.explaining and paused, "Обучение не начинается остановленным объяснением")
	var elapsed: float = kitchen.session.clock.elapsed_seconds
	kitchen.session.advance(900.0)
	expect(kitchen.session.clock.elapsed_seconds == elapsed and kitchen.queue == null, "Во время объяснения работает кухня/очередь")
	await lesson()
	kitchen.continue_lesson()
	kitchen.observe()
	expect(kitchen.step == 1, "Кнопка заменяет обязательное действие")
	await click(kitchen.get_node("Overlay/PhoneButton"))
	kitchen.observe()
	expect(kitchen.step == 2 and kitchen.explaining, "Ответ не открывает шаг чека")
	await lesson()
	await click(kitchen.receipt.get_node("ReceiptButton"))
	kitchen.observe()
	expect(kitchen.step == 2, "Открытый чек засчитан закрытым")
	await click(kitchen.receipt.get_node("Modal/CenterContainer/Content/Close"))
	kitchen.observe()
	expect(kitchen.step == 3, "Чтение/закрытие не засчитано")
	await lesson()
	await click(kitchen.receipt.get_node("ReceiptButton"))
	await click(kitchen.receipt.get_node("Modal/CenterContainer/Content/Board1"))
	await click(kitchen.receipt.get_node("Modal/CenterContainer/Content/Close"))
	kitchen._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	await ingredient(&"plain_lavash")
	tap(board_point(Vector2(0.5, 0.5)))
	kitchen.observe()
	expect(kitchen.step == 4, "Лаваш мышью не завершил шаг доски")
	await lesson()
	await ingredient(&"chicken")
	for index: int in range(10):
		var point: Vector2 = board_point(Vector2(0.3 + 0.1 * (index % 5), 0.4 + 0.2 * floorf(index / 5.0)))
		send(point, true)
		kitchen.session.advance(0.301)
		send(point, false)
	kitchen.observe()
	expect(kitchen.step == 5 and kitchen.explaining, "Нанесение мяса мышью не засчитано")
	await lesson()
	await click(kitchen.get_node("Overlay/PreparationStatus/Tools/Spatula"))
	send(board_point(Vector2(0.05, 0.5)), true)
	motion(board_point(Vector2(0.5, 0.5)))
	kitchen.session.advance(2.0)
	send(board_point(Vector2(0.5, 0.5)), false)
	kitchen.observe()
	expect(kitchen.step == 6, "Настоящая лопатка не исправила край")
	# Повтор контрольной точки дважды: никаких накопленных списаний/грязи/блюд.
	for cycle: int in range(2):
		kitchen.restart_checkpoint()
		await settle()
		kitchen = current_scene as TutorialController
		kitchen.set_process(false)
		expect(kitchen.step == 6 and kitchen.economy.expenses < 50.0 and kitchen.preparation.model.recycling.charges == 3 and kitchen.fulfillment.all_dishes().size() == 1 and kitchen.orders.snapshots().size() == 1, "Восстановление дублирует ресурсы/расходы")
	await lesson()
	kitchen._camera_rig.select_view(&"preparation")
	await process_frame
	await process_frame
	await click(kitchen.get_node("Overlay/PreparationStatus/Tools/Spatula"))
	var camera: Camera3D = kitchen.get_node("World/Kitchen/CameraRig").camera
	var spot: Vector2 = camera.unproject_position(Vector3(0, 1.031, 1.1))
	send(spot, true)
	kitchen.session.advance(1.0)
	send(spot, false)
	expect(kitchen.preparation.model.dirt.held_amount > 0.0, "Пятно недоступно мышью")
	kitchen._camera_rig.select_view(&"cleaning")
	await process_frame
	await process_frame
	await ingredient(InventoryService.RECOVERED_INGREDIENT, false)
	kitchen.observe()
	expect(kitchen.step == 7 and kitchen.explaining and kitchen.preparation.model.recycling.charges == 2, "Уборка/переработка не завершили часть 1")
	expect(kitchen.session.shift_elapsed_seconds == 0.0 and kitchen.phone.model.state == &"idle", "Учебные процессы создали время/события смены")
	if "--capture-part1" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t31"))
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("res://docs/test_reports/t31/part1.png") == OK, "Кадр не записан")
	TutorialController.checkpoint = 1

func lesson() -> void:
	await click(kitchen._continue)
	expect(not paused and not kitchen.explaining, "Объяснение не отпускает симуляцию")

func settle() -> void:
	await process_frame
	await process_frame

func send(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)

func motion(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)

func tap(point: Vector2) -> void:
	send(point, true)
	send(point, false)

func board_point(uv: Vector2) -> Vector2:
	var board: Node3D = kitchen.get_node("World/Kitchen/Stations/Board1")
	var camera: Camera3D = kitchen.get_node("World/Kitchen/CameraRig").camera
	return camera.unproject_position(board.to_global(Vector3((uv.x - 0.5) * PreparationService.LAVASH_SIZE.x, 0.064, (uv.y - 0.5) * PreparationService.LAVASH_SIZE.y)))

func ingredient(id: StringName, check_selected: bool = true) -> void:
	for node: Node in kitchen.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == id:
			var camera: Camera3D = kitchen.get_node("World/Kitchen/CameraRig").camera
			tap(camera.unproject_position(node.global_position))
			await settle()
			if check_selected: expect(kitchen.interaction.selected_ingredient_id == id, "Не выбран продукт %s" % id)
			return
	expect(false, "Нет источника %s" % id)
