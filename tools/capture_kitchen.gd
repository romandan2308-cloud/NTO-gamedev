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
	var rig: KitchenCameraRig = shift.get_node("World/CameraRig")
	for view_id: StringName in rig.view_ids():
		rig.select_view(view_id)
		await process_frame
		await RenderingServer.frame_post_draw
		var path: String = output.path_join(String(view_id) + ".png")
		var error: Error = root.get_texture().get_image().save_png(path)
		if error != OK:
			push_error("Не удалось сохранить снимок: %s" % path)
			quit(1)
			return
		print("CAPTURE: %s" % ProjectSettings.globalize_path(path))
	quit(0)
