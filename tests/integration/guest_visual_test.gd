extends "res://tests/integration/menu_generation_test.gd"

const FoldingSteps = preload("res://tests/support/folding_steps.gd")


func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.guests.set_process(false)
	var arrival := {"started_at": 0.0, "progress": 0.04, "guest_type": &"normal", "appearance_index": 0, "slot": 0}
	shift.guests._sync_approach(arrival)
	var arriving_audio: AudioStreamPlayer3D = shift.guests._approaching.get_node("Footsteps")
	expect(not arriving_audio.playing, "Слышен шаг, пока гость стоит снаружи")
	arrival.progress = 0.24
	shift.guests._sync_approach(arrival)
	expect(arriving_audio.playing and arriving_audio.stream.streams_count == 3, "Движение через дверь не запускает звук шага")
	arriving_audio.stop()
	shift.guests._sync_approach(arrival)
	expect(not arriving_audio.playing, "Повторный кадр без движения воспроизводит шаг")
	shift.guests._sync_approach({})
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var profiles: Array[StringName] = [&"normal",&"courier",&"neighbour",&"crispy"]
	for index: int in range(4):
		var id := StringName(str(index+1))
		shift.orders.create_order(id,catalog,&"medium",[&"plain_lavash",&"chicken"])
		shift.orders.configure_guest(id,0.0,120.0,profiles[index])
	shift.guests.refresh()
	expect(shift.guests._guests.size() == 4, "Максимальная очередь не показана")
	var courier: Node3D = shift.guests._guests[&"2"]
	var neighbour: Node3D = shift.guests._guests[&"3"]
	var crispy: Node3D = shift.guests._guests[&"4"]
	expect(courier.has_node("Head/Helmet") and courier.has_node("DeliveryPack"), "У курьера отсутствует шлем или рюкзак")
	expect(neighbour.has_node("Head/Spectacles1") and neighbour.has_node("Scarf"), "Образ соседки потерял очки или шарф")
	expect(crispy.has_node("Head/Hood") and not crispy.has_node("Head/Beard"), "Любитель хруста потерял силуэт из артбука")
	var ordinary_shapes: Array[int] = []
	for sequence: int in 4:
		var ordinary: Node3D = GuestModel.create(&"normal", sequence)
		ordinary_shapes.append(ordinary.get_meta(&"look"))
		ordinary.free()
	expect(ordinary_shapes == [GuestModel.Look.HOODIE, GuestModel.Look.COMMUTER, GuestModel.Look.BEANIE, GuestModel.Look.WORKER],
		"У обычных гостей повторяется модель")
	var rig: KitchenCameraRig = shift._camera_rig
	var queue_center: Vector3 = (shift.guests._queue_spot(1) + shift.guests._queue_spot(3)) * 0.5 + Vector3.UP * 1.6
	preload("res://tests/support/kitchen_look_steps.gd").aim(rig, shift.guests.to_global(queue_center))
	var camera: Camera3D = rig.camera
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
	var thanks := courier.get_node_or_null("Thanks") as Label3D
	expect(thanks != null and thanks.is_visible_in_tree() and thanks.text == "Спасибо, я побежал!"
		and thanks.position.y > courier.get_node("Head").position.y, "Благодарность не появилась над гостем")
	var neighbour_thanks := neighbour.get_node_or_null("Thanks") as Label3D
	expect(neighbour_thanks != null and neighbour_thanks.text == "Внучек, в этот раз не очень.", "У соседки неверная реплика при плохой оценке без причины")
	expect(not shift.guests._departing[&"1"].node.has_node("Thanks")
		and not crispy.has_node("Thanks"), "Благодарность зависит от оценки или появляется без выдачи")
	var start_height: float = thanks.position.y if thanks != null else 0.0
	shift.guests._process(0.5)
	expect(shift.guests._departing[&"2"].node.get_node("Arm1").rotation.z < -0.5, "Нет положительной реакции")
	expect(shift.guests._departing[&"2"].node.has_node("Arm1/Takeaway") and not shift.guests._departing[&"1"].node.has_node("Arm1/Takeaway"), "Заказ не появляется в руках после выдачи")
	expect(thanks != null and thanks.position.y > start_height, "Благодарность не поднимается")
	var departing_audio: AudioStreamPlayer3D = courier.get_node("Footsteps")
	expect(not departing_audio.playing, "Гость звучит, пока стоит с заказом")
	var exited_count: int = 0
	var previous_count: int = 3
	var heard_departure: bool = false
	for tick: int in 300:
		shift.guests._process(0.1)
		if tick == 6:
			expect(thanks != null and thanks.visible and thanks.modulate.a < 1.0, "Благодарность не затухает")
		if tick == 10:
			expect(thanks != null and not thanks.visible and thanks.is_queued_for_deletion(), "Благодарность осталась после окончания анимации")
		heard_departure = heard_departure or departing_audio.playing
		var n: int = shift.guests._departing.size()
		if n < previous_count:
			exited_count += 1
			previous_count = n
			expect(is_zero_approx(shift.guests._door.openness()), "Дверь осталась открытой после ухода")
		if n == 0:
			break
	expect(exited_count == 3, "Гости должны выходить строго по одному")
	expect(heard_departure, "После выдачи гость уходит без звука шагов")
	await process_frame
	expect(shift.guests._departing.is_empty() and shift.guests.get_child_count() == 1, "Ушедшие персонажи накапливаются")
	expect(shift.orders.complete(&"4", 70.0), "Не завершился заказ любителя хрустящей шаурмы")
	shift.guests.refresh()
	var crispy_thanks := crispy.get_node_or_null("Thanks") as Label3D
	expect(crispy_thanks != null and crispy_thanks.text == "От души брат", "У любителя хрустящей шаурмы неверная реплика")
	var ordinary_lines: Array[String] = ["Благодарю", "Спасибо", "Ай спасибо друг", "Спасибо мужик"]
	for index: int in ordinary_lines.size():
		var id := StringName(str(index + 5))
		expect(shift.orders.create_order(id, catalog, &"medium", [&"plain_lavash", &"chicken"]), "Не создан заказ обычного гостя")
		shift.guests.refresh()
		var guest: Node3D = shift.guests._guests[id]
		expect(shift.orders.complete(id, 60.0), "Не завершился заказ обычного гостя")
		shift.guests.refresh()
		var ordinary_thanks := guest.get_node_or_null("Thanks") as Label3D
		expect(ordinary_thanks != null and ordinary_thanks.text == ordinary_lines[index], "Перепутана реплика обычного гостя №" + String(id))
	_check_served_reactions(shift, catalog)
	await _check_thanks_placement(shift, catalog)
	if failures == 0: print("PASS: персонажи и визуальные состояния (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)


func _check_served_reactions(shift: ShiftController, catalog: GameDataCatalog) -> void:
	var cases: Array[Dictionary] = [
		{"profile": &"courier", "lavash": &"plain_lavash", "meat": &"chicken", "cook": true, "wait": 90.0,
			"cool": 0.0, "line": "Эх, я уже опаздываю.", "reason": &"waiting"},
		{"profile": &"neighbour", "lavash": &"cheese_lavash", "meat": &"beef", "cook": true, "wait": 0.0,
			"cool": 0.0, "line": "Внучек, я другое просила.", "reason": &"composition"},
		{"profile": &"crispy", "lavash": &"plain_lavash", "meat": &"chicken", "cook": false, "wait": 0.0,
			"cool": 0.0, "line": "Брат, с корочкой не вышло.", "reason": &"heat"},
		{"profile": &"crispy", "lavash": &"plain_lavash", "meat": &"chicken", "cook": true, "wait": 0.0,
			"cool": 65.0, "line": "Брат, она уже остыла.", "reason": &"cooling"},
	]
	var flow: OrderFulfillmentService = shift.fulfillment
	for index: int in cases.size():
		var sample: Dictionary = cases[index]
		var id := StringName(str(9 + index))
		expect(shift.orders.create_order(id, catalog, &"medium", [&"plain_lavash", &"chicken", &"cucumber"]), "Не создан заказ для проверки реплики")
		expect(shift.orders.configure_guest(id, flow.elapsed, 90.0 if sample.profile == &"courier" else 120.0, sample.profile), "Не назначен постоянный гость")
		shift.guests.refresh()
		var guest: Node3D = shift.guests._guests[id]
		var board: StringName = shift.orders.snapshot(id).board_id
		expect(shift.preparation.model.place_lavash(board, sample.lavash), "Лаваш для проверки реплики не положен")
		expect(shift.preparation.model.apply_ingredient(StringName("guest-line:" + String(id)), board, sample.meat, Vector2(0.5, 0.5), 4.5) > 0.0, "Начинка не нанесена")
		expect(FoldingSteps.complete(flow, id), "Блюдо для проверки реплики не свёрнуто")
		flow.advance(sample.wait, flow.elapsed + sample.wait)
		expect(flow.pickup(id), "Блюдо для проверки реплики не поднято")
		if sample.cook:
			expect(flow.drop(&"grill_1"), "Блюдо не попало на гриль")
			var heat: float = flow.dish(id).heat_target
			flow.advance(heat, flow.elapsed + heat)
			expect(flow.pickup(id), "Блюдо не снято с гриля")
		flow.advance(sample.cool, flow.elapsed + sample.cool)
		expect(flow.deliver_held(&"delivery_1"), "Не сработала выдача в проверке реплики")
		var outcome: Dictionary = flow.result(id)
		var penalties: Dictionary = outcome.get("penalties", {})
		expect(not outcome.get("success", true) and penalties.get(sample.reason, 0.0) > 0.0, "Блюдо не получило ожидаемый штраф")
		var thanks := guest.get_node_or_null("Thanks") as Label3D
		expect(thanks != null and thanks.text == sample.line, "Не появилась реплика о причине " + String(sample.reason))


func _check_thanks_placement(shift: ShiftController, catalog: GameDataCatalog) -> void:
	shift.session.start_shift()
	shift._camera_rig.select_view(&"delivery")
	await process_frame
	await process_frame
	var id: StringName = &"13"
	shift.orders.create_order(id, catalog, &"medium", [&"plain_lavash", &"chicken"])
	shift.orders.configure_guest(id, shift.fulfillment.elapsed, 90.0, &"courier")
	shift.guests.refresh()
	var guest: Node3D = shift.guests._guests[id]
	var number: Label3D = guest.get_node("Number")
	var camera: Camera3D = shift._camera_rig.camera
	var panel: Rect2 = shift._menu_bar.get_global_rect()
	guest.global_position += camera.project_position(panel.get_center(), 3.0) - number.global_position
	expect(shift._pause_button.is_visible_in_tree() and panel.has_point(camera.unproject_position(number.global_position)),
		"Положение гостя не воспроизводит пересечение с паузой")
	shift.orders.complete(id, 50.0)
	shift.guests.refresh()
	var thanks := guest.get_node_or_null("Thanks") as Label3D
	expect(thanks != null and thanks.text == "Ладно, всё равно не мне есть", "Курьер не произнёс новую реплику")
	if thanks == null:
		return
	var size: Vector2 = shift.guests._departing[id].thanks_size
	var half_width: float = size.x * thanks.global_basis.get_scale().x * 0.5
	var left_offset: Vector3 = -camera.global_basis.x.normalized() * half_width
	expect(camera.unproject_position(thanks.global_position + left_offset).x > panel.end.x, "Начало реплики появилось под панелью паузы")
	shift.guests._process(0.6)
	expect(camera.unproject_position(thanks.global_position + left_offset).x > panel.end.x, "При подъёме реплика вернулась под панель паузы")
	var clear_point := Vector2(panel.end.x + 390.0, panel.end.y + 160.0)
	guest.global_position += camera.project_position(clear_point, 3.0) - number.global_position
	shift.guests._process(0.1)
	expect(is_zero_approx(thanks.position.x - number.position.x), "Реплика сдвигается в свободной части экрана")
