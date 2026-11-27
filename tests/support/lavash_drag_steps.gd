extends RefCounted

const Look = preload("res://tests/support/kitchen_look_steps.gd")


static func begin(shift: ShiftController, ingredient: StringName) -> void:
	for node: Node in shift.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == ingredient:
			Look.aim(shift._camera_rig, node.global_position)
			button(shift, shift._camera_rig.camera.unproject_position(node.global_position), true)
			return


static func drag(shift: ShiftController, ingredient: StringName, number: int) -> void:
	var rig: KitchenCameraRig = shift._camera_rig
	var initial_angle: Vector2 = rig._overview_drag
	begin(shift, ingredient)
	button(shift, aim_at_board(shift, number), false)
	Look.drag(rig, (rig._overview_drag - initial_angle) * KitchenCameraRig.DRAG_PIXELS)
	await shift.get_tree().process_frame


static func aim_at_board(shift: ShiftController, number: int) -> Vector2:
	var board: Node3D = shift.get_node("World/Kitchen/Stations/Board%d" % number)
	var point: Vector3 = board.to_global(Vector3(0, 0.064, 0))
	Look.aim(shift._camera_rig, point)
	return shift._camera_rig.camera.unproject_position(point)


static func button(shift: ShiftController, point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	shift.get_viewport().push_input(event, true)
