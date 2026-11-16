class_name KitchenCameraRig
extends Node3D

signal view_changed(view_id: StringName)

var current_view: StringName = &""
var _views: Dictionary[StringName, Marker3D] = {}

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	for child: Node in $Views.get_children():
		var marker := child as Marker3D
		if marker != null:
			_views[StringName(marker.name)] = marker
	select_view(&"overview")


func view_ids() -> Array[StringName]:
	return _views.keys()


func view_name(view_id: StringName) -> String:
	if view_id == &"floor":
		return "Пол"
	return str(_views[view_id].get_meta("display_name")) if _views.has(view_id) else ""


func select_view(view_id: StringName) -> bool:
	if not _views.has(view_id):
		return false
	var marker: Marker3D = _views[view_id]
	var target: Vector3 = to_global(marker.get_meta("target"))
	if marker.global_position.is_equal_approx(target):
		push_error("Положение камеры совпадает с целью: %s" % view_id)
		return false
	camera.global_position = marker.global_position
	camera.look_at(target, global_basis.y)
	camera.fov = float(marker.get_meta("fov", 55.0))
	camera.make_current()
	current_view = view_id
	view_changed.emit(view_id)
	return true


func select_floor_view() -> void:
	var rules: FallRules = FallingDishBody.RULES
	camera.global_position = to_global(rules.camera_position)
	camera.look_at(to_global(rules.camera_target), global_basis.y)
	camera.fov = rules.camera_fov
	camera.make_current()
	current_view = &"floor"
	view_changed.emit(current_view)
