extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.get_node("World/ArtSample/SampleGuest").show()
	if DisplayServer.get_name() == "headless":
		print("VALID: художественный образец загружен; кадры требуют рендерера")
		await AudioTestCleanup.finish(self)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t33"))
	for view: StringName in [&"overview", &"preparation"]:
		shift.get_node("World/Kitchen/CameraRig").select_view(view)
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png("res://docs/test_reports/t33/%s.png" % view) != OK:
			await AudioTestCleanup.finish(self,1)
			return
	print("VALID: художественный образец сохранён в двух игровых ракурсах")
	await AudioTestCleanup.finish(self)
