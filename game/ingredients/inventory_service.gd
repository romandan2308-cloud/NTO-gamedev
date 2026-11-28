class_name InventoryService
extends RefCounted

signal stock_changed(ingredient_id: StringName, remaining: float)

class SetupResult extends RefCounted:
	var inventory: InventoryService
	var errors: PackedStringArray = PackedStringArray()


	func is_valid() -> bool:
		return inventory != null and errors.is_empty()


var _economy: EconomyService
var _sources: Dictionary[StringName, Dictionary] = {}
var _remaining: Dictionary[StringName, float] = {}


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


func has_stock(ingredient_id: StringName) -> bool:
	return _sources.has(ingredient_id) and (_sources[ingredient_id].unlimited or _remaining[ingredient_id] > 0.0)


func stock(ingredient_id: StringName) -> Dictionary:
	if not _sources.has(ingredient_id):
		return {}
	var source: Dictionary = _sources[ingredient_id]
	var snapshot: Dictionary = {
		"ingredient_id": ingredient_id,
		"display_name": source["display_name"],
		"unlimited": source["unlimited"],
		"unit": source["unit"],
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
	var expense: float = (actual / source["base_amount"]) * source["cost_per_portion"]
	var details: Dictionary = {
		"kind": "consume", "ingredient_id": ingredient_id,
		"requested_amount": requested_amount, "amount": actual,
	}
	if not source["unlimited"]:
		details["remaining_after"] = maxf(0.0, _remaining[ingredient_id] - actual)
	var result: EconomyService.Result = _economy._commit(operation_id, request, details, expense, 0.0)
	if result.status == EconomyService.Status.APPLIED and not source["unlimited"]:
		_remaining[ingredient_id] = details["remaining_after"]
		stock_changed.emit(ingredient_id, _remaining[ingredient_id])
	return result
