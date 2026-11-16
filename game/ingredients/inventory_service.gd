class_name InventoryService
extends RefCounted

const RECOVERED_INGREDIENT: StringName = &"mystery_filling"


class SetupResult extends RefCounted:
	var inventory: InventoryService
	var errors: PackedStringArray = PackedStringArray()


	func is_valid() -> bool:
		return inventory != null and errors.is_empty()


var _economy: EconomyService
var _sources: Dictionary[StringName, Dictionary] = {}
var _remaining: Dictionary[StringName, float] = {}
var _recovered: float = 0.0

var recovered_amount: float:
	get:
		return _recovered


static func create(catalog: GameDataCatalog, economy: EconomyService) -> SetupResult:
	var result := SetupResult.new()
	if catalog == null or economy == null:
		result.errors.append("Для запасов нужны каталог и финансовый журнал")
		return result
	result.errors.append_array(catalog.validation_errors())
	if not economy.entries().is_empty():
		result.errors.append("Новые запасы требуют нового пустого журнала")
	if not result.errors.is_empty():
		return result
	var recovered: IngredientDefinition = catalog.find_ingredient(RECOVERED_INGREDIENT)
	if recovered == null or not recovered.unlimited:
		result.errors.append("Резерв требует бесконечного источника таинственной начинки")
		return result
	var inventory := InventoryService.new()
	inventory._economy = economy
	for ingredient: IngredientDefinition in catalog.ingredients:
		var is_sheet: bool = ingredient.category == "lavash"
		inventory._sources[ingredient.id] = {
			"display_name": ingredient.display_name,
			"unlimited": ingredient.unlimited,
			"base_amount": ingredient.base_amount.value,
			"cost_per_portion": ingredient.cost_per_portion.value,
			"unit": &"sheet" if is_sheet else &"game_units",
		}
		if not ingredient.unlimited:
			var amount: float = ingredient.initial_stock.value * (1.0 if is_sheet else ingredient.base_amount.value)
			if not is_finite(amount) or (is_sheet and amount != floorf(amount)):
				result.errors.append("Некорректный начальный остаток: %s" % ingredient.id)
			inventory._remaining[ingredient.id] = amount
	if result.errors.is_empty():
		result.inventory = inventory
	return result


func stock(ingredient_id: StringName) -> Dictionary:
	if not _sources.has(ingredient_id):
		return {}
	var source: Dictionary = _sources[ingredient_id]
	var snapshot: Dictionary = {
		"ingredient_id": ingredient_id,
		"display_name": source["display_name"],
		"unlimited": source["unlimited"],
		"unit": source["unit"],
		"recovered": _recovered if ingredient_id == RECOVERED_INGREDIENT else 0.0,
	}
	if not source["unlimited"]:
		snapshot["remaining"] = _remaining[ingredient_id]
	return snapshot


func stocks() -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	for ingredient_id: StringName in _sources:
		snapshots.append(stock(ingredient_id))
	return snapshots


func consume(operation_id: StringName, ingredient_id: StringName, requested_amount: float) -> EconomyService.Result:
	if not _sources.has(ingredient_id):
		return EconomyService.reject("Неизвестный продукт: %s" % ingredient_id)
	var source: Dictionary = _sources[ingredient_id]
	if not is_finite(requested_amount) or requested_amount <= 0.0 or (source["unit"] == &"sheet" and requested_amount != floorf(requested_amount)):
		return EconomyService.reject("Нужно положительное количество; лаваш расходуется целыми листами")
	var request: Dictionary = {"kind": "consume", "ingredient_id": ingredient_id, "requested_amount": requested_amount}
	var replay: EconomyService.Result = _economy._replay(operation_id, request)
	if replay != null:
		return replay
	var actual: float = requested_amount if source["unlimited"] else minf(requested_amount, _remaining[ingredient_id])
	if actual == 0.0:
		return EconomyService.reject("Продукт закончился: %s" % source["display_name"])
	var recovered: float = minf(actual, _recovered) if ingredient_id == RECOVERED_INGREDIENT else 0.0
	var paid: float = actual - recovered
	var expense: float = (paid / source["base_amount"]) * source["cost_per_portion"]
	var details: Dictionary = {
		"kind": "consume", "ingredient_id": ingredient_id,
		"requested_amount": requested_amount, "amount": actual,
		"recovered_amount": recovered, "paid_amount": paid,
	}
	if not source["unlimited"]:
		details["remaining_after"] = maxf(0.0, _remaining[ingredient_id] - actual)
	var result: EconomyService.Result = _economy._commit(operation_id, request, details, expense, 0.0)
	if result.status == EconomyService.Status.APPLIED:
		if not source["unlimited"]:
			_remaining[ingredient_id] = details["remaining_after"]
		_recovered = maxf(0.0, _recovered - recovered)
	return result


# Внутренняя команда резервирования; заряды/источник проверяет RecyclingService.
func restore_recovered(operation_id: StringName, amount: float) -> EconomyService.Result:
	if not is_finite(amount) or amount <= 0.0:
		return EconomyService.reject("Восстановленное количество должно быть конечным и положительным")
	var request: Dictionary = {"kind": "recover", "ingredient_id": RECOVERED_INGREDIENT, "amount": amount}
	var replay: EconomyService.Result = _economy._replay(operation_id, request)
	if replay != null:
		return replay
	var next_amount: float = _recovered + amount
	if not is_finite(next_amount):
		return EconomyService.reject("Восстановленный запас вышел за числовой диапазон")
	var result: EconomyService.Result = _economy._commit(operation_id, request, request, 0.0, 0.0)
	if result.status == EconomyService.Status.APPLIED:
		_recovered = next_amount
	return result
