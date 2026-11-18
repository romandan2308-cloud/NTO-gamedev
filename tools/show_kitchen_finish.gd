extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.session.start_shift()
	for number: int in [1,2]:
		var id := StringName(str(number))
		var board := StringName("board_%d" % number)
		shift.orders.bind_board(id,board)
		var order: Dictionary = shift.orders.snapshot(id)
		for line: Dictionary in order.lines:
			if String(line.id).ends_with("lavash"):
				shift.preparation.model.place_lavash(board,line.id)
		for line: Dictionary in order.lines:
			if not shift.preparation.model.can_apply(line.id): continue
			for index: int in range(15):
				var uv := Vector2(0.25+0.1*(index%5),0.3+0.2*floorf(index/5.0))
				shift.preparation.model.apply_ingredient(StringName("art:%d:%s:%d" % [number,line.id,index]),board,line.id,uv,line.amount/shift.preparation.model.source(line.id).rate/15.0)
	shift.preparation.sync_views()
	await capture(shift,&"preparation","assembly")
	for number: int in [1,2]:
		var id := StringName(str(number))
		for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
			shift.fulfillment.fold_edge(id,edge)
			shift.session.advance(DishModel.GEOMETRY.fold_seconds)
		shift.fulfillment.pickup(id)
		shift.fulfillment.drop(StringName("grill_%d" % number))
	shift.session.advance(20.0)
	shift.preparation.sync_views()
	await capture(shift,&"grill","grill")
	shift.grill._sound.stop()
	shift.grill._sound.stream = null
	print("VALID: кухня, сборка и корочка отрисованы")
	await AudioTestCleanup.finish(self)

func capture(shift: ShiftController, view: StringName, label: String) -> void:
	shift.get_node("World/Kitchen/CameraRig").select_view(view)
	if DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/" + ("t37" if "--atmosphere" in OS.get_cmdline_user_args() else "t34")))
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/test_reports/%s/%s.png" % ["t37" if "--atmosphere" in OS.get_cmdline_user_args() else "t34",label])
