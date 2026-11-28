class_name FallController
extends Node

var _shift: ShiftController
var _bodies: Dictionary[StringName, FallingDishBody] = {}


func configure(shift: ShiftController) -> void:
	_shift = shift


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
		body.filling_spilled.connect(_shift.surface.scatter)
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
