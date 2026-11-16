class_name SurfaceDirt
extends RefCounted

const CELL_SIZE: float = 0.08 # provisional: видимая клетка поверхности, не порция переработки
var _cells: Dictionary[Vector2i, Dictionary] = {}

var blocked: bool:
	get:
		return not _cells.is_empty()

func deposit(ingredient: StringName, amount: float, position: Vector3) -> void:
	assert(amount > 0.0 and is_finite(amount) and position.is_finite())
	var key := Vector2i(floori(position.x / CELL_SIZE), floori(position.z / CELL_SIZE))
	if not _cells.has(key):
		_cells[key] = {"position": position, "amounts": {}}
	var amounts: Dictionary = _cells[key].amounts
	amounts[ingredient] = amounts.get(ingredient, 0.0) + amount

func snapshot() -> Dictionary:
	return _cells.duplicate(true)
