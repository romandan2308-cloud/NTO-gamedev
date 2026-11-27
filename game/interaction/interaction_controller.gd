class_name InteractionController
extends Node

enum ToolMode { INSPECT, SCOOP, SAUCE, LAVASH, SPATULA, CARRY, FOLD }

signal selection_changed
signal view_requested(view_id: StringName)
signal world_pressed(target: KitchenFocusArea, position: Vector3)
signal world_released(target: KitchenFocusArea, position: Vector3)
signal world_drop_target(target: KitchenFocusArea)
signal empty_world_pressed(position: Vector2)
signal gesture_cancelled

var selected_station_id: StringName = &""
var selected_ingredient_id: StringName = &""
var tool_mode: ToolMode = ToolMode.INSPECT
var carrying_dish: bool = false
var dragging_lavash: bool = false
var _camera: Camera3D
var _catalog: GameDataCatalog
var _enabled: bool = false
var _ui_blocked: bool = false
var _sequence: int = 0
var _world_gesture: bool = false
var _pressed_target: WeakRef
var _pointer_position: Vector2 = Vector2.ZERO
var _pointer_available: bool = false

var pointer_position: Vector2:
	get:
		return _pointer_position

var gesture_active: bool:
	get:
		return _world_gesture


func configure(camera: Camera3D, catalog: GameDataCatalog) -> void:
	_camera = camera
	_catalog = catalog


func set_enabled(value: bool) -> void:
	_enabled = value
	if not value:
		cancel_gesture()


func set_ui_blocked(value: bool) -> void:
	if _ui_blocked != value:
		_ui_blocked = value
		cancel_gesture()


func clear_selection() -> void:
	selected_station_id = &""
	selected_ingredient_id = &""
	tool_mode = ToolMode.INSPECT
	cancel_gesture()
	selection_changed.emit()


func select_tool(mode: ToolMode) -> bool:
	if mode not in ToolMode.values():
		return false
	tool_mode = mode
	selected_ingredient_id = &""
	cancel_gesture()
	selection_changed.emit()
	return true


func selected_ingredient() -> IngredientDefinition:
	return _catalog.find_ingredient(selected_ingredient_id) if _catalog != null else null


func select_station(target: KitchenFocusArea) -> bool:
	if not is_instance_valid(target) or target.station_id.is_empty():
		return false
	selected_station_id = target.station_id
	var ingredient: IngredientDefinition = _catalog.find_ingredient(target.station_id) if _catalog != null else null
	if ingredient != null:
		selected_ingredient_id = ingredient.id
		match ingredient.category:
			"sauce": tool_mode = ToolMode.SAUCE
			"lavash": tool_mode = ToolMode.LAVASH
			_: tool_mode = ToolMode.SCOOP
	selection_changed.emit()
	return true


func cancel_gesture() -> void:
	var was_active: bool = _world_gesture
	_world_gesture = false
	_pressed_target = null
	_pointer_available = false
	if was_active:
		gesture_cancelled.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer_position = event.position
		# GUI может поглотить движение: не оставляем старую точку нанесения.
		_pointer_available = false
		return
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_pointer_position = click.position
	_pointer_available = false
	if click.pressed:
		_sequence += 1
		cancel_gesture()
	else:
		# GUI может поглотить release: после диспетчеризации отменяем
		# незавершённый мировой жест, не превращая его в отпускание.
		call_deferred("_cancel_after_release", _sequence)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _enabled and not _ui_blocked and _world_gesture:
			_pointer_available = true
			get_viewport().set_input_as_handled()
		return
	var click := event as InputEventMouseButton
	if not _enabled or _ui_blocked or click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit: Dictionary = _pick(click.position)
	if click.pressed:
		var target := hit.get("collider") as KitchenFocusArea
		if target == null:
			empty_world_pressed.emit(click.position)
			get_viewport().set_input_as_handled()
			return
		_world_gesture = true
		_pointer_available = true
		_pressed_target = weakref(target)
		select_station(target)
		if _can_request_view(target):
			view_requested.emit(target.view_id)
		world_pressed.emit(target, hit["position"])
	elif _world_gesture:
		var target := _pressed_target.get_ref() as KitchenFocusArea if _pressed_target != null else null
		if not is_instance_valid(target) or hit.is_empty():
			cancel_gesture()
			return
		_world_gesture = false
		_pressed_target = null
		world_drop_target.emit(hit["collider"] as KitchenFocusArea)
		world_released.emit(target, hit["position"])
	get_viewport().set_input_as_handled()


func camera_hover_target(position: Vector2, rig: KitchenCameraRig) -> KitchenFocusArea:
	if not _enabled or _ui_blocked or _world_gesture or carrying_dish or dragging_lavash or rig.overview_dragging:
		return null
	var target := _pick(position).get("collider") as KitchenFocusArea
	if target == null or not _can_request_view(target) or target.view_id == rig.current_view:
		return null
	return target if rig.has_view(target.view_id) else null


func _can_request_view(target: KitchenFocusArea) -> bool:
	return target.station_id != &"work_surface" and not carrying_dish


func gesture_hit() -> Dictionary:
	return _pick(_pointer_position) if _world_gesture and _pointer_available and _enabled and not _ui_blocked else {}


func _pick(position: Vector2) -> Dictionary:
	if not is_instance_valid(_camera):
		return {}
	var origin: Vector3 = _camera.project_ray_origin(position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + _camera.project_ray_normal(position) * _camera.far, 2)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)


func _cancel_after_release(sequence: int) -> void:
	if sequence == _sequence:
		cancel_gesture()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_gesture()


func _exit_tree() -> void:
	cancel_gesture()
