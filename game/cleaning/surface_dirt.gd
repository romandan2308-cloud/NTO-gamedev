class_name SurfaceDirt
extends RefCounted

enum Surface { COUNTER, BOARD_1, BOARD_2 }

const CELL_SIZE: float = 0.08 # provisional: шаг группировки остатков
const PICK_RADIUS: float = 0.12 # provisional: радиус лопатки в плоскости XZ
const NEIGHBOURS: Array[Vector3i] = [Vector3i.ZERO, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
var _cells: Dictionary[Vector3i, Dictionary] = {}
var _spatula: Dictionary[StringName, float] = {}
var _held_pile: int = -1
var _next_pile: int = 0
var _ineligible: Dictionary[int, bool] = {}
var last_error: String = ""

var has_residue: bool:
	get:
		return not _cells.is_empty() or not _spatula.is_empty()

var held_amount: float:
	get:
		return _total(_spatula)

func deposit(ingredient: StringName, amount: float, position: Vector3, surface_id: Surface = Surface.COUNTER) -> void:
	assert(amount > 0.0 and is_finite(amount) and position.is_finite())
	var key := Vector3i(floori(position.x / CELL_SIZE), surface_id, floori(position.z / CELL_SIZE))
	var joined: Array[int] = []
	for offset: Vector3i in NEIGHBOURS:
		if _cells.has(key + offset):
			var neighbour: int = _cells[key + offset].pile_id
			if not joined.has(neighbour):
				joined.append(neighbour)
	var pile: int
	if joined.is_empty():
		_next_pile += 1
		pile = _next_pile
	else:
		joined.sort()
		pile = joined[0]
		for id: int in joined:
			if _ineligible.has(id):
				_ineligible[pile] = true
		# Слияние и последующее разделение не создают новые идентичности.
		for cell: Dictionary in _cells.values():
			if joined.has(cell.pile_id):
				cell.pile_id = pile
		if joined.has(_held_pile):
			_held_pile = pile
	if not _cells.has(key):
		_cells[key] = {"position": position, "amounts": {}, "pile_id": pile}
	var amounts: Dictionary = _cells[key].amounts
	amounts[ingredient] = amounts.get(ingredient, 0.0) + amount

func snapshot() -> Dictionary:
	return _cells.duplicate(true)


func held_snapshot() -> Dictionary:
	return {"pile_id": _held_pile, "amounts": _spatula.duplicate(true)}


func collect(position: Vector3, amount: float, surface_id: Surface = Surface.COUNTER) -> float:
	last_error = ""
	if not position.is_finite() or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var nearest := Vector3i.ZERO
	var distance: float = PICK_RADIUS * PICK_RADIUS
	var found: bool = false
	for key: Vector3i in _cells:
		if key.y != surface_id:
			continue
		var point: Vector3 = _cells[key].position
		var squared: float = Vector2(point.x - position.x, point.z - position.z).length_squared()
		if squared <= distance:
			nearest = key
			distance = squared
			found = true
	if not found:
		return 0.0
	var cell: Dictionary = _cells[nearest]
	if not _spatula.is_empty() and cell.pile_id != _held_pile:
		last_error = "Сначала выгрузите лопатку в мусор"
		return 0.0
	_held_pile = cell.pile_id
	var amounts: Dictionary = cell.amounts
	var total: float = _total(amounts)
	var taken: float = minf(amount, total)
	for ingredient: StringName in amounts:
		var part: float = amounts[ingredient] * (taken / total)
		_spatula[ingredient] = _spatula.get(ingredient, 0.0) + part
		amounts[ingredient] -= part
	if taken == total:
		_cells.erase(nearest)
	return taken


func dump_to_trash() -> bool:
	last_error = ""
	if _spatula.is_empty():
		return false
	# Частично выброшенная кучка уже не является полностью собранной.
	_ineligible[_held_pile] = true
	_spatula.clear()
	_held_pile = -1
	return true


func recyclable_pile() -> int:
	if _spatula.is_empty() or _ineligible.has(_held_pile):
		return -1
	for cell: Dictionary in _cells.values():
		if cell.pile_id == _held_pile:
			return -1
	return _held_pile


func finish_recycling(pile: int) -> bool:
	if pile < 0 or recyclable_pile() != pile:
		return false
	return dump_to_trash() # Закрывает идентичность и освобождает только лопатку.


func _total(amounts: Dictionary) -> float:
	var total: float = 0.0
	for amount: float in amounts.values():
		total += amount
	return total
