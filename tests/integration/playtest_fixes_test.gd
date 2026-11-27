extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(90.0 if "--capture" in OS.get_cmdline_user_args() else 25.0).timeout.connect(func() -> void:
		push_error("Не завершена проверка замечаний плейтеста")
		await AudioTestCleanup.finish(self, 1))
	_catalog = GameDataCatalog.load_checked().catalog
	await _open_working_scene()
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/FoldTool"))
	_expect((_shift.get_node("Overlay/PreparationStatus/Tools/Readout") as Label).text.contains("сгиб 1/4"), "Нет подсказки о текущем шаге")
	await _capture_fix("fold-left")
	for id: StringName in OrderFulfillmentService.FOLD_EDGES:
		var edge: KitchenFocusArea = _shift.get_node("World/Kitchen/Stations/Board1/Fold_" + String(id))
		var markers: Array[Node] = edge.find_children("*", "MeshInstance3D", false, false)
		_expect(not markers.is_empty() and (markers[0] as Node3D).is_visible_in_tree(), "PT-01: активный край не виден в обычной смене: %s" % id)
		var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
		var point: Vector2 = camera.unproject_position(edge.global_position)
		_send_button(point, true)
		_send_button(point, false)
		_shift.session.advance(DishModel.GEOMETRY.fold_seconds)
		await _settle()
	_expect(_shift.fulfillment.dish(&"1").readiness == DishModel.Readiness.FOLDED, "Четыре показанных края не свернули блюдо")
	var id: StringName = _shift.fulfillment.dish(&"1").id
	var expense: float = _shift.economy.expenses
	for station_name: String in ["Board1", "Board2", "Grill1", "Grill2", "Delivery1", "Delivery2"]:
		var station: KitchenFocusArea = _shift.get_node("World/Kitchen/Stations/" + station_name)
		var mesh: MeshInstance3D = station.get_node("Board" if station_name.begins_with("Board") else "Plate" if station_name.begins_with("Grill") else "Bottom")
		var bounds: AABB = mesh.mesh.get_aabb()
		var top: float = mesh.global_position.y + bounds.end.y
		_expect(_shift.fulfillment.pickup(&"1") and _shift.fulfillment.release_held(Vector3(station.global_position.x, top + 0.7, station.global_position.z)), "Не началось свободное падение над " + station_name)
		_shift.preparation.sync_views()
		var body: FallingDishBody = _shift.falls._bodies[id]
		for frame: int in range(100):
			await physics_frame
		var shape: CollisionShape3D = body.get_child(0)
		var box: BoxShape3D = shape.shape
		var bottom: float = INF
		for x: float in [-0.5, 0.5]:
			for y: float in [-0.5, 0.5]:
				for z: float in [-0.5, 0.5]:
					bottom = minf(bottom, shape.to_global(box.size * Vector3(x, y, z)).y)
		_expect(bottom >= top - 0.025, "PT-02: блюдо прошло сквозь %s: низ %.3f < верх %.3f" % [station_name, bottom, top])
		_expect(_shift.fulfillment.dish(&"1").id == id and _shift.economy.expenses == expense, "Изменился ID/расход при падении")
		if station_name == "Grill1":
			(_shift.get_node("World/Kitchen/CameraRig") as KitchenCameraRig).select_view(&"grill")
			await _capture_fix("resting-grill")
	var rig: KitchenCameraRig = _shift.get_node("World/Kitchen/CameraRig")
	rig.select_view(&"overview")
	_shift.fulfillment.pickup(&"1")
	_shift.interaction.select_tool(InteractionController.ToolMode.CARRY)
	_shift.preparation.sync_views()
	var point: Vector2 = rig.camera.unproject_position(Vector3(0.25, 1.03, 1.15))
	var hit: Dictionary = _shift.interaction._pick(point)
	_expect(not hit.is_empty() and hit.collider.station_id == &"work_surface", "Не выбрана свободная столешница для отпускания")
	var camera_pose: Transform3D = rig.camera.global_transform
	_send_button(point, true)
	_send_button(point, false)
	await _settle()
	var state: Dictionary = _shift.fulfillment.dish(&"1")
	_expect(state.location_id in [&"falling", &"floor"] and state.floor_position.distance_to(hit.position) < 0.1, "Отпускание использует другую точку вместо поверхности под мышью")
	_expect(rig.camera.global_transform == camera_pose, "Камера скачет во время отпускания")
	if _failures == 0:
		print("PASS: исправления плейтеста — сгибы и поверхности (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self, 0 if _failures == 0 else 1)


func _capture_fix(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t41"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t41/%s.png" % id) == OK, "Не записан кадр исправления")
