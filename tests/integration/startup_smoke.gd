extends SceneTree

const MENU_PATH: String = "res://game/ui/main_menu.tscn"
const SHIFT_PATH: String = "res://game/shift/shift.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if change_scene_to_file(MENU_PATH) != OK:
		_fail("Главное меню не загружается")
		return
	await process_frame
	await process_frame

	for cycle: int in range(3):
		if current_scene == null or current_scene.scene_file_path != MENU_PATH:
			_fail("Не открыто главное меню в цикле %d" % cycle)
			return
		var start_button: Button = current_scene.get_node("Center/Menu/StartButton")
		await _click(start_button)
		if current_scene == null or current_scene.scene_file_path != SHIFT_PATH:
			_fail("Нажатие «Начать» не открывает 3D-сцену")
			return
		var camera: Camera3D = current_scene.get_node("Camera3D")
		if not camera.is_current() or current_scene.get_node_or_null("Floor/CollisionShape3D") == null:
			_fail("В стартовой 3D-сцене отсутствует камера или коллизия пола")
			return
		var back_button: Button = current_scene.get_node("Overlay/Margin/Controls/BackButton")
		await _click(back_button)

	if current_scene == null or current_scene.scene_file_path != MENU_PATH:
		_fail("Возврат в главное меню не выполнен")
		return
	print("PASS: 3 цикла меню → 3D-сцена → меню через нажатия мыши")
	quit(0)


func _click(button: Button) -> void:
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
		await process_frame
	await process_frame
	await process_frame


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
