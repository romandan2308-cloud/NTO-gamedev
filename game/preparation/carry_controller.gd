class_name CarryController
extends Node

const SHAKE_SPEED: float = 4.1
const SHAKE_DISTANCE: float = 0.24
var _shift: ShiftController
var _tracked: StringName
var _shake_distance: float = 0.0
var _last_point: Vector3 = Vector3.ZERO
var _last_camera_basis: Basis = Basis.IDENTITY
var _cooldown: float = 0.0


func configure(shift: ShiftController) -> void:
	_shift = shift
	shift.interaction.world_pressed.connect(_pressed)
	shift.interaction.empty_world_pressed.connect(_empty_pressed)


func _process(delta: float) -> void:
	if _shift == null:
		return
	var order: StringName = _shift.fulfillment.held_order
	if order.is_empty() or not _shift.preparation._can_work():
		_tracked = &""
		return
	var camera: Camera3D = _shift._camera_rig.camera
	var cursor: Vector2 = _shift.interaction.pointer_position
	var origin: Vector3 = camera.project_ray_origin(cursor)
	var direction_to_cursor: Vector3 = camera.project_ray_normal(cursor)
	var plane := Plane(Vector3.UP, 1.7)
	var hit: Variant = plane.intersects_ray(origin, direction_to_cursor)
	var point: Vector3 = origin + direction_to_cursor * 3.0
	if hit != null and origin.distance_squared_to(hit) < 9.0:
		point = hit
	var host: Node3D = _shift.get_node("World/CarriedDish")
	host.global_position = point
	var rotating_view: bool = not _last_camera_basis.is_equal_approx(camera.global_basis)
	_last_camera_basis = camera.global_basis
	if _tracked != order or delta <= 0.0 or rotating_view or _shift._camera_rig.overview_dragging:
		_tracked = order
		_last_point = point
		_shake_distance = 0.0
		_cooldown = 0.10
		return
	var motion: Vector3 = point - _last_point
	_last_point = point
	_cooldown = maxf(0.0, _cooldown - delta)
	var speed: float = motion.length() / maxf(delta, 0.001)
	if speed < SHAKE_SPEED:
		_shake_distance = maxf(0.0, _shake_distance - delta * 1.4)
		return
	_shake_distance += motion.length()
	if _shake_distance < SHAKE_DISTANCE or _cooldown > 0.0:
		return
	_shake_distance = 0.0
	_cooldown = 0.14
	var direction: Vector3 = -motion.normalized()
	var lost: Dictionary = _shift.fulfillment.shake_held(clampf(speed * 0.026, 0.16, 0.59), Vector2(direction.x, direction.z))
	if not lost.is_empty():
		_shift.surface.scatter(lost, point, direction)
		_shift.preparation.sync_views()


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
		elif target_slot in OrderFulfillmentService.DELIVERY_SLOTS:
			if flow.deliver_held(target_slot):
				_shift.preparation.show_message("Гость забрал заказ.")
			else:
				_shift.preparation.show_message(flow.last_error)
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


func _release(at_point: Vector3 = Vector3.INF) -> void:
	_process(0.0)
	var position: Vector3 = _shift.get_node("World/CarriedDish").global_position
	if at_point.is_finite():
		var state: Dictionary = _shift.fulfillment.dish(_shift.fulfillment.held_order)
		var height: float = maxf(0.42, position.y - at_point.y) if state.readiness == DishModel.Readiness.ASSEMBLING else 0.04
		position = at_point + Vector3.UP * height
	if _shift.fulfillment.release_held(position):
		_shift.preparation.show_message("Блюдо падает. Нажмите на него в общем виде, чтобы подобрать.")
	_shift.preparation.sync_views()
	_shift._refresh_order_boards()
	_shift._refresh_view_caption()
	_shift.fulfillment_panel.refresh()
