extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Для снимка нужен дисплей с рендерингом, например X11 с программным OpenGL")
		quit(1)
		return
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var output: String = args[0] if not args.is_empty() else "user://kitchen_captures"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
		push_error("Не удалось создать папку снимков: %s" % output)
		quit(1)
		return
	if change_scene_to_file("res://game/shift/shift.tscn") != OK:
		quit(1)
		return
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	var rig: KitchenCameraRig = shift.get_node("World/Kitchen/CameraRig")
	for view_id: StringName in rig.view_ids():
		rig.select_view(view_id)
		await process_frame
		await RenderingServer.frame_post_draw
		if not _save_capture(output.path_join(String(view_id) + ".png")):
			return
	if args.has("--input-demo"):
		rig.select_view(&"preparation")
		await process_frame
		var chicken: KitchenFocusArea
		# Ищем по стабильному ID, имена узлов не являются API выбора продукта.
		for node: Node in shift.get_node("World/Kitchen/Stations").get_children():
			if node is KitchenFocusArea and node.station_id == &"chicken":
				chicken = node
				break
		if chicken == null:
			push_error("Нет контейнера курицы для снимка выбора")
			quit(1)
			return
		_click_at(rig.camera.unproject_position(chicken.global_position))
		await process_frame
		await RenderingServer.frame_post_draw
		if not _save_capture(output.path_join("selected.png")):
			return
		var help_button: Button = shift.get_node("Overlay/Margin/Controls/HelpButton")
		_click_at(help_button.get_global_rect().get_center())
		await process_frame
		await RenderingServer.frame_post_draw
		if not _save_capture(output.path_join("help.png")):
			return
	quit(0)


func _save_capture(path: String) -> bool:
	if root.get_texture().get_image().save_png(path) != OK:
		push_error("Не удалось сохранить снимок: %s" % path)
		quit(1)
		return false
	print("CAPTURE: %s" % ProjectSettings.globalize_path(path))
	return true


func _click_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)
