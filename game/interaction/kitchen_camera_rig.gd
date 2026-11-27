class_name KitchenCameraRig
extends Node3D

signal view_changed(view_id: StringName)

const REFERENCE_ASPECT: float = 1280.0 / 720.0
const OVERVIEW: StringName = &"overview"
const DRAG_PIXELS := Vector2(490.0, 280.0)

@export_range(0.0, 85.0, 1.0, "suffix:°") var overview_up_degrees: float = 23.0
@export_range(0.0, 85.0, 1.0, "suffix:°") var overview_down_degrees: float = 79.0

var current_view: StringName = &""
var interaction: InteractionController
var overview_dragging: bool = false
var _views: Dictionary[StringName, KitchenViewMarker] = {}

var _active_marker: KitchenViewMarker
var _base_basis: Basis
var _cursor_angles: Vector2
var _current_angles: Vector2
var _overview_drag: Vector2
var _overview_pitch: float
var _previous_mouse_mode: Input.MouseMode
var _reference_fov: float = 55.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	for child: Node in $Views.get_children():
		var marker := child as KitchenViewMarker
		if marker != null:
			_views[StringName(marker.name)] = marker
	get_window().mouse_exited.connect(reset_cursor_look)
	get_window().focus_exited.connect(_stop_overview_drag)
	get_viewport().size_changed.connect(_fit_fov)
	select_view(OVERVIEW)


func _input(event: InputEvent) -> void:
	if current_view == OVERVIEW:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_stop_overview_drag()
		elif overview_dragging and event is InputEventMouseMotion and not _is_aim_locked():
			_overview_drag = (_overview_drag - event.screen_relative / DRAG_PIXELS).clamp(-Vector2.ONE, Vector2.ONE)
			_cursor_angles = _overview_angles()
		if overview_dragging and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if interaction != null and interaction.dragging_lavash and not event.pressed:
				interaction.cancel_gesture()
			get_viewport().set_input_as_handled()
		return
	if _active_marker == null or not event is InputEventMouseMotion or _is_aim_locked():
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var cursor: Vector2 = (event.position * 2.0 / viewport_size - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	_cursor_angles = _active_marker.cursor_angles(cursor)


func _unhandled_input(event: InputEvent) -> void:
	if current_view != OVERVIEW or _is_aim_locked() or overview_dragging:
		return
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_RIGHT or not click.pressed:
		return
	overview_dragging = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_viewport().set_input_as_handled()


func _overview_angles() -> Vector2:
	# The slope of sine reaches zero at each stop. Reversing the drag
	# moves immediately away from the stop, without accumulated overshoot.
	var pitch_limit: float = deg_to_rad(overview_up_degrees) - _overview_pitch if _overview_drag.y >= 0.0 else deg_to_rad(overview_down_degrees) + _overview_pitch
	return Vector2(sin(_overview_drag.y * PI / 2.0) * pitch_limit, sin(_overview_drag.x * PI / 2.0) * PI / 2.0)


func _stop_overview_drag() -> void:
	if overview_dragging:
		overview_dragging = false
		Input.mouse_mode = _previous_mouse_mode


func _exit_tree() -> void:
	_stop_overview_drag()


func _process(delta: float) -> void:
	if _active_marker == null or _current_angles == _cursor_angles or _is_aim_locked():
		return
	_current_angles = _current_angles.lerp(_cursor_angles, 1.0 - exp(-12.0 * delta))
	if _current_angles.is_equal_approx(_cursor_angles):
		_current_angles = _cursor_angles
	_apply_look()


func _apply_look() -> void:
	if current_view == OVERVIEW:
		camera.basis = Basis(Vector3.UP, _current_angles.y) * _base_basis * Basis(Vector3.RIGHT, _current_angles.x)
	else:
		camera.basis = _base_basis * Basis.from_euler(Vector3(_current_angles.x, _current_angles.y, 0.0))


func _is_aim_locked() -> bool:
	return interaction != null and ((interaction.gesture_active and not interaction.dragging_lavash) or (current_view != OVERVIEW and interaction.carrying_dish))


func set_cursor_look_enabled(enabled: bool) -> void:
	set_process_input(enabled)
	set_process_unhandled_input(enabled)
	if not enabled:
		_stop_overview_drag()
		reset_cursor_look()


func reset_cursor_look() -> void:
	if current_view != OVERVIEW:
		_cursor_angles = Vector2.ZERO


func _set_base_view(marker: KitchenViewMarker) -> void:
	_active_marker = marker
	_base_basis = camera.basis
	_cursor_angles = Vector2.ZERO
	_current_angles = Vector2.ZERO


func has_view(view_id: StringName) -> bool:
	return _views.has(view_id)


func view_ids() -> Array[StringName]:
	return _views.keys()


func view_name(view_id: StringName) -> String:
	return str(_views[view_id].get_meta("display_name")) if _views.has(view_id) else ""


func select_view(view_id: StringName) -> bool:
	if not _views.has(view_id):
		return false
	if current_view == view_id:
		view_changed.emit(view_id)
		return true
	var marker: KitchenViewMarker = _views[view_id]
	var target: Vector3 = to_global(marker.get_meta("target"))
	if marker.global_position.is_equal_approx(target):
		push_error("Положение камеры совпадает с целью: %s" % view_id)
		return false
	_stop_overview_drag()
	camera.global_position = marker.global_position
	camera.look_at(target, global_basis.y)
	_reference_fov = float(marker.get_meta("fov", 55.0))
	_fit_fov()
	_set_base_view(marker)
	camera.make_current()
	current_view = view_id
	if view_id == OVERVIEW:
		_overview_pitch = asin(clampf(-_base_basis.z.y, -1.0, 1.0))
		_cursor_angles = _overview_angles()
		_current_angles = _cursor_angles
		_apply_look()
	view_changed.emit(view_id)
	return true


func _fit_fov() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	# Keep the workstations inside the horizontal frame on narrower displays.
	var width_factor: float = maxf(1.0, REFERENCE_ASPECT * size.y / size.x)
	var half_angle: float = deg_to_rad(_reference_fov) * 0.5
	camera.fov = rad_to_deg(2.0 * atan(tan(half_angle) * width_factor))
