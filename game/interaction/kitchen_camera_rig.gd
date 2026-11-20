class_name KitchenCameraRig
extends Node3D

signal view_changed(view_id: StringName)

const REFERENCE_ASPECT: float = 1280.0 / 720.0

var current_view: StringName = &""
var interaction: InteractionController
var _views: Dictionary[StringName, KitchenViewMarker] = {}

var _active_marker: KitchenViewMarker
var _base_basis: Basis
var _cursor_angles: Vector2
var _current_angles: Vector2
var _reference_fov: float = 55.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	for child: Node in $Views.get_children():
		var marker := child as KitchenViewMarker
		if marker != null:
			_views[StringName(marker.name)] = marker
	get_window().mouse_exited.connect(reset_cursor_look)
	get_viewport().size_changed.connect(_fit_fov)
	select_view(&"overview")


func _input(event: InputEvent) -> void:
	if _active_marker == null or not event is InputEventMouseMotion or _is_aim_locked():
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var cursor: Vector2 = (event.position * 2.0 / viewport_size - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	_cursor_angles = _active_marker.cursor_angles(cursor)


func _process(delta: float) -> void:
	if _active_marker == null or _current_angles == _cursor_angles or _is_aim_locked():
		return
	_current_angles = _current_angles.lerp(_cursor_angles, 1.0 - exp(-12.0 * delta))
	if _current_angles.is_equal_approx(_cursor_angles):
		_current_angles = _cursor_angles
	camera.basis = _base_basis * Basis.from_euler(Vector3(_current_angles.x, _current_angles.y, 0.0))


func _is_aim_locked() -> bool:
	return interaction != null and (interaction.gesture_active or interaction.carrying_dish)


func set_cursor_look_enabled(enabled: bool) -> void:
	set_process_input(enabled)
	if not enabled:
		reset_cursor_look()


func reset_cursor_look() -> void:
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
	if view_id == &"floor":
		return "Пол"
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
	camera.global_position = marker.global_position
	camera.look_at(target, global_basis.y)
	_reference_fov = float(marker.get_meta("fov", 55.0))
	_fit_fov()
	_set_base_view(marker)
	camera.make_current()
	current_view = view_id
	view_changed.emit(view_id)
	return true


func select_floor_view() -> void:
	var rules: FallRules = FallingDishBody.RULES
	camera.global_position = to_global(rules.camera_position)
	camera.look_at(to_global(rules.camera_target), global_basis.y)
	_reference_fov = rules.camera_fov
	_fit_fov()
	_set_base_view(null)
	camera.make_current()
	current_view = &"floor"
	view_changed.emit(current_view)


func _fit_fov() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	# Keep the workstations inside the horizontal frame on narrower displays.
	var width_factor: float = maxf(1.0, REFERENCE_ASPECT * size.y / size.x)
	var half_angle: float = deg_to_rad(_reference_fov) * 0.5
	camera.fov = rad_to_deg(2.0 * atan(tan(half_angle) * width_factor))
