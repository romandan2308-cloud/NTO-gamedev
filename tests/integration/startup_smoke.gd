extends SceneTree

const MENU_PATH: String = "res://game/ui/main_menu.tscn"
const SHIFT_PATH: String = "res://game/shift/shift.tscn"

var _waiting_for_exit: bool = false
var _failed: bool = false
var _escape_exit: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(10.0).timeout.connect(_on_timeout)
	if "--escape-exit" in OS.get_cmdline_user_args():
		await _verify_escape_exit()
		return
	var startup_scene: String = ProjectSettings.get_setting("application/run/main_scene", "")
	if startup_scene != MENU_PATH:
		_fail("Главное меню не назначено сценой запуска проекта")
		return
	if change_scene_to_file(startup_scene) != OK:
		_fail("Главное меню не загружается")
		return
	await process_frame
	await process_frame

	for cycle: int in range(3):
		if current_scene == null or current_scene.scene_file_path != MENU_PATH:
			_fail("Не открыто главное меню в цикле %d" % cycle)
			return
		if not _check(_ingredient_labels_match(false), "В главном меню видны подписи продуктов"):
			return
		var start_button := current_scene.get_node_or_null("Center/Menu/StartButton") as Button
		var menu_camera: Camera3D = root.get_camera_3d()
		var overview: Vector3 = current_scene.get_node("World/Kitchen/CameraRig/Views/overview").global_position
		var initial_distance := menu_camera.global_position.distance_to(overview)
		if not _check(initial_distance > 1.0, "Камера меню должна быть отодвинута от кухни"):
			return
		var ceiling: MeshInstance3D = current_scene.get_node("World/Kitchen/Room/Ceiling")
		var ceiling_bottom: float = (ceiling.global_transform * ceiling.get_aabb()).position.y
		if not _check(_camera_below_ceiling(menu_camera, ceiling_bottom), "Камера меню начинается над потолком"):
			return
		var menu: Node = current_scene
		if not await _click(start_button):
			return
		var approached: bool = false
		while current_scene == menu:
			var distance: float = menu_camera.global_position.distance_to(overview)
			approached = approached or (distance > 0.0 and distance < initial_distance)
			if not _check(_camera_below_ceiling(menu_camera, ceiling_bottom), "Камера меню пересекает потолок на пути к кухне"):
				return
			await process_frame
			if not _check(root.get_camera_3d() != null, "При переходе на кухню пропала активная камера"):
				return
		if not _check(approached, "Камера меню не приближается к общему виду"):
			return
		await process_frame
		await process_frame
		if current_scene == null or current_scene.scene_file_path != SHIFT_PATH:
			_fail("Нажатие «Начать» не открывает 3D-сцену")
			return
		if not _check(_ingredient_labels_match(true), "Подписи продуктов не появились после «Играть»"):
			return
		var camera: Camera3D = current_scene.get_node("World/Kitchen/CameraRig/Camera3D")
		if not camera.global_position.is_equal_approx(overview) or not camera.is_current() or current_scene.get_node_or_null("World/Floor/CollisionShape3D") == null:
			_fail("В стартовой 3D-сцене отсутствует камера или коллизия пола")
			return
		var shift := current_scene as ShiftController
		if not _check(shift.session.phase == ShiftSession.Phase.READY and shift.session.shift_elapsed_seconds == 0.0, "Новое открытие смены не очищает состояние"):
			return
		if cycle == 0 and not await _verify_shift_and_pause(shift):
			return
		if cycle == 2:
			var key := InputEventKey.new()
			key.keycode = KEY_M
			key.pressed = true
			root.push_input(key, true)
			await process_frame
			await process_frame
			if not _check(shift.shortcuts_visible and shift.get_node("Overlay/Margin/Controls/BackButton").is_visible_in_tree(), "Клавиша M не показала меню"):
				return
		var back_button := shift.get_node("Overlay/ReportPanel/Frame/Layout/Footer/MenuButton" if shift.session.phase == ShiftSession.Phase.REPORT else "Overlay/Margin/Controls/BackButton") as Button
		if cycle == 1:
			if not await _click(shift.get_node("Overlay/Margin/Controls/StartShiftButton") as Button):
				return
			if not await _click(shift.get_node("Overlay/Margin/Controls/PauseButton") as Button):
				return
			back_button = shift.get_node("Overlay/PauseScreen/Center/Buttons/MenuButton") as Button
		if not await _click(back_button):
			return
		if not _check(not paused, "Возврат из смены оставил всё приложение на паузе"):
			return

	if current_scene == null or current_scene.scene_file_path != MENU_PATH:
		_fail("Возврат в главное меню не выполнен")
		return
	print("PASS: 3 цикла меню → 3D-сцена → меню через нажатия мыши")
	print("PASS: начало смены, пауза, физика, границы и возврат в меню")
	_waiting_for_exit = true
	var exit_button := current_scene.get_node_or_null("Center/Menu/ExitButton") as Button
	if not _send_click(exit_button):
		return
	# После запроса выхода не оставляем корутину ждать следующего кадра.
	create_timer(0.5).timeout.connect(_on_exit_not_closed)


func _camera_below_ceiling(camera: Camera3D, ceiling_bottom: float) -> bool:
	var near_top: Vector3 = camera.project_position(Vector2(root.get_visible_rect().size.x / 2.0, 0.0), camera.near)
	return maxf(camera.global_position.y, near_top.y) < ceiling_bottom


func _verify_escape_exit() -> void:
	if not _check(change_scene_to_file(SHIFT_PATH) == OK, "Не открылась смена для проверки Esc"):
		return
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.session.start_shift()
	shift.session.pause()
	if not _check(paused, "Пауза не включилась для проверки Esc"):
		return
	_escape_exit = true
	_waiting_for_exit = true
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key, true)
	create_timer(0.5).timeout.connect(_on_exit_not_closed)


func _verify_shift_and_pause(shift: ShiftController) -> bool:
	if not _check(shift.session.advance(100.0) == 0.0, "Таймер идёт до явного начала смены"):
		return false
	if not await _click(shift.get_node("Overlay/Margin/Controls/StartShiftButton") as Button):
		return false
	if not _check(shift.session.phase == ShiftSession.Phase.SHIFT and shift.session.shift_elapsed_seconds > 0.0, "Обработка кадров не продвигает игровое время"):
		return false
	# Дальше время подаётся моделью, без ожидания десяти реальных минут.
	shift.set_process(false)
	shift.session.advance(3.0 - shift.session.shift_elapsed_seconds)
	var clock: ShiftWallClock = shift.wall_clock
	if not _check(not shift.has_node("Overlay/Margin/Controls/Clock") and is_equal_approx(clock.progress, 3.0 / 600.0), "UI не показывает время модели"):
		return false
	var probe := RigidBody3D.new()
	probe.position = Vector3(0, 2, 0)
	probe.can_sleep = false
	var collision := CollisionShape3D.new()
	collision.shape = SphereShape3D.new()
	probe.add_child(collision)
	shift.get_node("World").add_child(probe)
	for frame: int in range(3):
		await physics_frame
	await process_frame
	if not _check(probe.position.y < 2.0, "Проверочный объект не участвует в физической симуляции"):
		return false
	if not await _click(shift.get_node("Overlay/Margin/Controls/PauseButton") as Button):
		return false
	if not _check(paused and shift.session.clock.paused and not shift.get_node("World").visible and shift.get_node("Overlay/PauseScreen").visible, "Пауза не скрывает кухню и не останавливает дерево"):
		return false
	var frozen_position: Vector3 = probe.position
	var frozen_clock: float = clock._minute.rotation.z
	for frame: int in range(3):
		await physics_frame
	await process_frame
	if not _check(probe.position.is_equal_approx(frozen_position), "Физический объект двигается во время паузы"):
		return false
	if not _check(shift.session.advance(100.0) == 0.0 and shift.session.shift_elapsed_seconds == 3.0 and clock._minute.rotation.z == frozen_clock, "Модель времени изменилась на паузе"):
		return false
	if not await _click(shift.get_node("Overlay/PauseScreen/Center/Buttons/ResumeButton") as Button):
		return false
	if not _check(not paused and shift.get_node("World").visible and not shift.get_node("Overlay/PauseScreen").visible, "Продолжение не восстанавливает кухню"):
		return false
	for frame: int in range(3):
		await physics_frame
	await process_frame
	if not _check(probe.position.y < frozen_position.y, "Физика не возобновилась после паузы"):
		return false
	shift.session.advance(537.0)
	if not _check(shift.session.phase == ShiftSession.Phase.CLOSING and is_equal_approx(clock.progress, 0.9), "Нет состояния закрытия на 9 минутах"):
		return false
	shift.session.advance(1000.0)
	if not _check(shift.session.phase == ShiftSession.Phase.REPORT and is_equal_approx(clock.progress, 1.0), "Конец смены не зафиксирован на 10 минутах"):
		return false
	if not _check(not (shift.get_node("Overlay/Margin/Controls/PauseButton") as Button).visible and shift.session.advance(20.0) == 0.0, "После завершения смена продолжает работать"):
		return false
	var final_position: Vector3 = probe.position
	for frame: int in range(3):
		await physics_frame
	await process_frame
	if not _check(paused and probe.position.is_equal_approx(final_position), "Физика продолжает работать после завершения смены"):
		return false
	probe.queue_free()
	return true


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
	return condition


func _click(button: Button) -> bool:
	if not _send_click(button):
		return false
	await process_frame
	await process_frame
	return true


func _send_click(button: Button) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		_fail("Кнопка отсутствует, скрыта или отключена")
		return false
	var position: Vector2 = button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)
	return true


func _finalize() -> void:
	if _waiting_for_exit and not _failed:
		print("PASS: Esc завершил приложение на паузе" if _escape_exit else "PASS: кнопка «Выйти» завершила приложение")


func _on_timeout() -> void:
	_fail("Проверка запуска не завершилась за 10 секунд")


func _on_exit_not_closed() -> void:
	_fail("Esc не завершает приложение" if _escape_exit else "Кнопка «Выйти» не завершает приложение")


func _fail(message: String) -> void:
	_failed = true
	push_error(message)
	await AudioTestCleanup.finish(self,1)


func _ingredient_labels_match(expected: bool) -> bool:
	var stations: Node = current_scene.get_node("World/Kitchen/Stations")
	var count: int = 0
	for label: Label3D in stations.find_children("Label", "Label3D"):
		if not label.is_in_group(&"ingredient_label"):
			continue
		count += 1
		if label.is_visible_in_tree() != expected:
			return false
	return count == 12
