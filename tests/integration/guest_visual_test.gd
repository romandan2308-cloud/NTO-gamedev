extends "res://tests/integration/menu_generation_test.gd"
func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var profiles: Array[StringName] = [&"normal",&"courier",&"neighbour",&"crispy"]
	for index: int in range(4):
		var id := StringName(str(index+1))
		shift.orders.create_order(id,catalog,&"medium",[&"plain_lavash",&"chicken"])
		shift.orders.configure_guest(id,0.0,120.0,profiles[index])
	shift.guests.refresh()
	expect(shift.guests._guests.size() == 4, "Максимальная очередь не показана")
	var camera: Camera3D = shift.get_node("World/Kitchen/CameraRig").camera
	for guest: Node3D in shift.guests._guests.values():
		expect(root.get_visible_rect().has_point(camera.unproject_position(guest.global_position + Vector3.UP*1.6)), "Голова гостя за кадром")
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t35"))
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("res://docs/test_reports/t35/queue.png") == OK, "Нет кадра очереди")
	shift.orders.cancel(&"1")
	shift.orders.complete(&"2",90.0)
	shift.orders.complete(&"3",30.0)
	shift.guests.refresh()
	expect(shift.guests._guests.size() == 1 and shift.guests._departing.size() == 3, "Визуальный уход задерживает/теряет освобождение очереди")
	expect(shift.guests._departing[&"1"].reaction == &"cancelled" and shift.guests._departing[&"2"].reaction == &"happy" and shift.guests._departing[&"3"].reaction == &"unhappy", "Реакции отмены и оценок перепутаны")
	shift.guests._process(0.5)
	expect(shift.guests._departing[&"2"].node.get_node("Arm1").rotation.z < -0.5, "Нет положительной реакции")
	expect(shift.guests._departing[&"2"].node.has_node("Arm1/Takeaway") and not shift.guests._departing[&"1"].node.has_node("Arm1/Takeaway"), "Заказ не появляется в руках после выдачи")
	var exited_count: int = 0
	var previous_count: int = 3
	for tick: int in 300:
		shift.guests._process(0.1)
		var n: int = shift.guests._departing.size()
		if n < previous_count:
			exited_count += 1
			previous_count = n
			expect(is_zero_approx(shift.guests._door.openness()), "Дверь осталась открытой после ухода")
		if n == 0:
			break
	expect(exited_count == 3, "Гости должны выходить строго по одному")
	await process_frame
	expect(shift.guests._departing.is_empty() and shift.guests.get_child_count() == 1, "Ушедшие персонажи накапливаются")
	if failures == 0: print("PASS: персонажи и визуальные состояния (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
