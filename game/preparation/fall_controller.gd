class_name FallController
extends Node

var _shift: ShiftController
var _bodies: Dictionary[StringName, FallingDishBody] = {}
var _floor_button: Button


func configure(shift: ShiftController) -> void:
	_shift = shift
	var button := Button.new()
	_floor_button = button
	button.name = "FloorButton"
	button.text = "Пол"
	button.position = Vector2(24, 238)
	button.size = Vector2(235, 44)
	button.add_theme_font_size_override("font_size", 20)
	shift.get_node("Overlay").add_child(button)
	button.pressed.connect(func() -> void:
		if _shift.preparation._can_work():
			get_viewport().set_input_as_handled()
			(_shift.get_node("World/Kitchen/CameraRig") as KitchenCameraRig).select_floor_view())
	shift.session.pause_changed.connect(func(_paused: bool) -> void: _refresh_button())
	shift.session.phase_changed.connect(func(_phase: ShiftSession.Phase) -> void: _refresh_button())
	_refresh_button()


func _refresh_button() -> void:
	_floor_button.visible = not _shift.session.clock.paused and _shift.session.phase in [ShiftSession.Phase.TUTORIAL, ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING]


func host_for(state: Dictionary, filling_top: float) -> FallingDishBody:
	var id: StringName = state.id
	if _bodies.has(id) and _bodies[id].sequence != state.fall_sequence:
		_bodies[id].freeze = true
		_bodies[id].queue_free()
		_bodies.erase(id)
	if not _bodies.has(id):
		var body := FallingDishBody.new()
		body.name = "FallingDish_" + String(id).replace(":", "_")
		body.configure(state, _shift.fulfillment, filling_top)
		_shift.get_node("World").add_child(body)
		body.global_position = state.floor_position
		_bodies[id] = body
	return _bodies[id]


func prune() -> void:
	for id: StringName in _bodies.keys():
		var state: Dictionary = _shift.fulfillment.dish(_bodies[id].order_id)
		if state.is_empty() or state.location_id not in [&"falling", &"floor"]:
			_bodies[id].freeze = true
			_bodies[id].queue_free()
			_bodies.erase(id)
