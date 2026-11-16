class_name EconomyService
extends RefCounted

enum Status { APPLIED, REPLAYED, REJECTED }


class Result extends RefCounted:
	var status: Status = Status.REJECTED
	var error: String = ""
	var entry: Dictionary = {}


	func is_ok() -> bool:
		return status != Status.REJECTED


var _records: Dictionary[StringName, Dictionary] = {}
var _entries: Array[Dictionary] = []
var _closed: bool = false
var _expenses: float = 0.0
var _revenue: float = 0.0
var _expense_correction: float = 0.0
var _revenue_correction: float = 0.0

var expenses: float:
	get:
		return _expenses

var revenue: float:
	get:
		return _revenue

var profit: float:
	get:
		return _revenue - _expenses


func entries() -> Array[Dictionary]:
	return _entries.duplicate(true)


func record_revenue(operation_id: StringName, amount: float) -> Result:
	if not is_finite(amount) or amount < 0.0:
		return reject("Выручка должна быть конечной и неотрицательной")
	var request: Dictionary = {"kind": "revenue", "amount": amount}
	return _commit(operation_id, request, request, 0.0, amount)


static func reject(message: String) -> Result:
	var result := Result.new()
	result.error = message
	return result


# Внутренний протокол InventoryService: повтор проверяется до изменения запасов.
func _replay(operation_id: StringName, request: Dictionary) -> Result:
	if not _records.has(operation_id):
		return null
	var record: Dictionary = _records[operation_id]
	if record["request"] != request:
		return reject("ID операции уже использован с другими параметрами: %s" % operation_id)
	return _result(Status.REPLAYED, record["entry"])


func _commit(operation_id: StringName, request: Dictionary, details: Dictionary, expense: float, income: float) -> Result:
	if _closed: return reject("Смена завершена")
	if String(operation_id).strip_edges().is_empty():
		return reject("Отсутствует ID операции")
	var replay: Result = _replay(operation_id, request)
	if replay != null:
		return replay
	if not is_finite(expense) or not is_finite(income) or expense < 0.0 or income < 0.0:
		return reject("Некорректная сумма операции")
	# Компенсированное суммирование: дробные нанесения не округляются до копеек.
	var expense_step: float = expense - _expense_correction
	var income_step: float = income - _revenue_correction
	var next_expenses: float = _expenses + expense_step
	var next_revenue: float = _revenue + income_step
	if not is_finite(next_expenses) or not is_finite(next_revenue):
		return reject("Сумма журнала вышла за числовой диапазон")
	var entry: Dictionary = details.duplicate(true)
	entry["operation_id"] = operation_id
	entry["expense"] = expense
	entry["revenue"] = income
	_records[operation_id] = {"request": request.duplicate(true), "entry": entry}
	_entries.append(entry)
	_expense_correction = (next_expenses - _expenses) - expense_step
	_revenue_correction = (next_revenue - _revenue) - income_step
	_expenses = next_expenses
	_revenue = next_revenue
	return _result(Status.APPLIED, entry)


func _result(status: Status, entry: Dictionary) -> Result:
	var result := Result.new()
	result.status = status
	result.entry = entry.duplicate(true)
	return result

func close() -> void:
	_closed = true
