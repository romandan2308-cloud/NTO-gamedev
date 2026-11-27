class_name SurfaceDirt
extends RefCounted

enum Surface { COUNTER, BOARD_1, BOARD_2, FLOOR, LAVASH_COUNTER, GRILL_COUNTER, SERVICE_COUNTER }
signal spilled(ingredient: StringName, position: Vector3, key: Vector3i, layer: int, launch_from: Vector3)

const CELL_SIZE: float = 0.08
var _cells: Dictionary[Vector3i, Dictionary] = {}

var has_residue: bool:
	get:
		return not _cells.is_empty()


func deposit(ingredient: StringName, amount: float, position: Vector3, surface_id: Surface = Surface.COUNTER,
		launch_from: Vector3 = Vector3.INF) -> void:
	assert(amount > 0.0 and is_finite(amount) and position.is_finite())
	var key := Vector3i(floori(position.x / CELL_SIZE), surface_id, floori(position.z / CELL_SIZE))
	if not _cells.has(key):
		_cells[key] = {"position": position, "amounts": {}}
	var amounts: Dictionary = _cells[key].amounts
	var layer: int = amounts.size()
	var is_new: bool = not amounts.has(ingredient)
	amounts[ingredient] = amounts.get(ingredient, 0.0) + amount
	if is_new:
		spilled.emit(ingredient, position, key, layer, launch_from)


func snapshot() -> Dictionary:
	return _cells.duplicate(true)
