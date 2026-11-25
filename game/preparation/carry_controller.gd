class_name CarryController
extends Node

var _shift: ShiftController


func configure(shift: ShiftController) -> void:
	_shift = shift
	shift.interaction.world_pressed.connect(_pressed)
	shift.interaction.empty_world_pressed.connect(_empty_pressed)


func _process(_delta: float) -> void:
	if _shift == null or _shift.fulfillment.held_order.is_empty():
		return
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	var cursor: Vector2 = _shift.interaction.pointer_position
	var plane := Plane(Vector3.UP, 1.7)
	var point: Variant = plane.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	if point != null:
		_shift.get_node("World/CarriedDish").global_position = point


func _pressed(target: KitchenFocusArea, _point: Vector3) -> void:
	if not _shift.preparation._can_work() or target.station_id == &"phone":
		return
	var flow: OrderFulfillmentService = _shift.fulfillment
	var target_slot: StringName = target.station_id
	var item: Dictionary = {}
	if String(target.station_id).begins_with("dish:"):
		for dish: Dictionary in flow.all_dishes():
			if "dish:%s" % dish.id == String(target.station_id):
				item = dish
				target_slot = dish.location_id
				break
	elif _shift.interaction.tool_mode == InteractionController.ToolMode.CARRY:
		item = flow.at_slot(target_slot)
	if not flow.held_order.is_empty():
		if target_slot == &"trash":
			flow.discard(flow.held_order)
			_shift.preparation.show_message("Блюдо выброшено без возврата продуктов.")
		elif target_slot not in OrderFulfillmentService.SLOTS:
			_release(_point)
			return
		elif flow.drop(target_slot):
			_shift.preparation.show_message("Блюдо помещено на рабочее место.")
		else:
			_shift.preparation.show_message(flow.last_error)
	elif not item.is_empty():
		if flow.pickup(item.order_id):
			_shift.interaction.select_tool(InteractionController.ToolMode.CARRY)
			(_shift.get_node("World/Kitchen/CameraRig") as KitchenCameraRig).select_view(&"overview")
			_shift.preparation.show_message("Блюдо №%s в руках. Нажмите на свободное место." % item.order_id)
		else:
			_shift.preparation.show_message(flow.last_error)
	_shift.preparation.sync_views()
	_shift._refresh_order_boards()
	_shift._refresh_view_caption()
	_shift.folding.refresh()
	_shift.fulfillment_panel.refresh()
	_process(0.0)


func _empty_pressed(_position: Vector2) -> void:
	if _shift.preparation._can_work() and not _shift.fulfillment.held_order.is_empty():
		_release()


func _release(at_point: Vector3 = Vector3(INF, INF, INF)) -> void:
	_process(0.0)
	var position: Vector3 = at_point + Vector3(0, 0.04, 0) if at_point.is_finite() else _shift.get_node("World/CarriedDish").global_position
	if _shift.fulfillment.release_held(position):
		_shift.preparation.show_message("Блюдо падает. Нажмите на него в общем виде, чтобы подобрать.")
	_shift.preparation.sync_views()
	_shift._refresh_order_boards()
	_shift._refresh_view_caption()
	_shift.fulfillment_panel.refresh()
