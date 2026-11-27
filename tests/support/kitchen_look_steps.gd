extends RefCounted


static func aim(rig: KitchenCameraRig, target: Vector3) -> void:
	var direction: Vector3 = rig.camera.global_position.direction_to(target)
	var yaw: float = atan2(-direction.x, -direction.z)
	var pitch: float = asin(direction.y) - rig._overview_pitch
	var limit: float = deg_to_rad(rig.overview_up_degrees) - rig._overview_pitch if pitch >= 0.0 else deg_to_rad(rig.overview_down_degrees) + rig._overview_pitch
	var desired := Vector2(asin(clampf(yaw / (PI / 2.0), -1.0, 1.0)), asin(clampf(pitch / limit, -1.0, 1.0))) / (PI / 2.0)
	drag(rig, (rig._overview_drag - desired) * KitchenCameraRig.DRAG_PIXELS)


static func drag(rig: KitchenCameraRig, relative: Vector2) -> void:
	button(rig, true)
	motion(rig, relative)
	button(rig, false)
	rig._process(2.0)


static func button(rig: KitchenCameraRig, pressed: bool) -> void:
	var viewport: Viewport = rig.get_viewport()
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
	event.pressed = pressed
	event.position = viewport.get_visible_rect().get_center()
	event.global_position = event.position
	viewport.push_input(event, true)


static func motion(rig: KitchenCameraRig, relative: Vector2) -> void:
	var viewport: Viewport = rig.get_viewport()
	var event := InputEventMouseMotion.new()
	event.position = viewport.get_visible_rect().get_center()
	event.global_position = event.position
	event.relative = relative
	event.screen_relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if rig.overview_dragging else 0
	viewport.push_input(event, true)
