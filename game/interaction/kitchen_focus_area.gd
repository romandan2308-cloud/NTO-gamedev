class_name KitchenFocusArea
extends Area3D

signal focus_requested(view_id: StringName)

@export var station_id: StringName = &""
@export var view_id: StringName = &"overview"
@export var display_name: String = ""


func _input_event(_camera: Node, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		focus_requested.emit(view_id)
		get_viewport().set_input_as_handled()
