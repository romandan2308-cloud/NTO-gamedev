extends SceneTree

const MENU_PATH: String = "res://game/ui/main_menu.tscn"
const SHIFT_PATH: String = "res://game/shift/shift.tscn"

var _waiting_for_exit: bool = false
var _failed: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(10.0).timeout.connect(_on_timeout)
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
		var start_button := current_scene.get_node_or_null("Center/Menu/StartButton") as Button
		if not await _click(start_button):
			return
		if current_scene == null or current_scene.scene_file_path != SHIFT_PATH:
			_fail("Нажатие «Начать» не открывает 3D-сцену")
			return
		var camera: Camera3D = current_scene.get_node("Camera3D")
		if not camera.is_current() or current_scene.get_node_or_null("Floor/CollisionShape3D") == null:
			_fail("В стартовой 3D-сцене отсутствует камера или коллизия пола")
			return
		var back_button := current_scene.get_node_or_null("Overlay/Margin/Controls/BackButton") as Button
		if not await _click(back_button):
			return

	if current_scene == null or current_scene.scene_file_path != MENU_PATH:
		_fail("Возврат в главное меню не выполнен")
		return
	print("PASS: 3 цикла меню → 3D-сцена → меню через нажатия мыши")
	_waiting_for_exit = true
	var exit_button := current_scene.get_node_or_null("Center/Menu/ExitButton") as Button
	if not _send_click(exit_button):
		return
	# После запроса выхода не оставляем корутину ждать следующего кадра.
	create_timer(0.5).timeout.connect(_on_exit_not_closed)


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
		print("PASS: кнопка «Выйти» завершила приложение")


func _on_timeout() -> void:
	_fail("Проверка запуска не завершилась за 10 секунд")


func _on_exit_not_closed() -> void:
	_fail("Кнопка «Выйти» не завершает приложение")


func _fail(message: String) -> void:
	_failed = true
	push_error(message)
	quit(1)
