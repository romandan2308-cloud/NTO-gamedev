class_name GameDataCatalog
extends Resource

const DEFAULT_PATH: String = "res://data/game_catalog.tres"

@export var ingredients: Array[IngredientDefinition] = []
@export var sizes: Array[PortionSizeDefinition] = []
@export var balance: BalanceDefinition


class LoadResult extends RefCounted:
	var catalog: GameDataCatalog
	var errors: PackedStringArray = PackedStringArray()


	func is_valid() -> bool:
		return catalog != null and errors.is_empty()


static func load_checked(path: String = DEFAULT_PATH) -> LoadResult:
	var result := LoadResult.new()
	if not ResourceLoader.exists(path):
		result.errors.append("catalog: отсутствует ресурс %s" % path)
		return result
	var candidate := ResourceLoader.load(path) as GameDataCatalog
	if candidate == null:
		result.errors.append("catalog: ресурс %s не является GameDataCatalog" % path)
		return result
	result.errors = candidate.validation_errors()
	if result.errors.is_empty():
		result.catalog = candidate
	return result


func find_ingredient(ingredient_id: StringName) -> IngredientDefinition:
	for ingredient: IngredientDefinition in ingredients:
		if ingredient != null and ingredient.id == ingredient_id:
			return ingredient
	return null


func find_size(size_id: StringName) -> PortionSizeDefinition:
	for size: PortionSizeDefinition in sizes:
		if size != null and size.id == size_id:
			return size
	return null


func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if ingredients.is_empty():
		errors.append("catalog.ingredients: список продуктов пуст")
	if sizes.is_empty():
		errors.append("catalog.sizes: список размеров пуст")
	var ingredient_ids: Dictionary[StringName, bool] = {}
	for ingredient: IngredientDefinition in ingredients:
		if ingredient == null:
			errors.append("catalog.ingredients: отсутствует ресурс продукта")
			continue
		errors.append_array(ingredient.validation_errors())
		if ingredient_ids.has(ingredient.id):
			errors.append("catalog.ingredients: повторяющийся ID %s" % ingredient.id)
		ingredient_ids[ingredient.id] = true
	var size_ids: Dictionary[StringName, bool] = {}
	for size: PortionSizeDefinition in sizes:
		if size == null:
			errors.append("catalog.sizes: отсутствует ресурс размера")
			continue
		errors.append_array(size.validation_errors())
		if size_ids.has(size.id):
			errors.append("catalog.sizes: повторяющийся ID %s" % size.id)
		size_ids[size.id] = true
	if balance == null:
		errors.append("catalog.balance: отсутствует ресурс баланса")
	else:
		errors.append_array(balance.validation_errors())
		var base_size: PortionSizeDefinition = find_size(balance.base_size_id)
		if base_size == null:
			errors.append("balance.base_size_id: неизвестный ID %s" % balance.base_size_id)
		elif base_size.multiplier != null and not is_equal_approx(base_size.multiplier.value, 1.0):
			errors.append("balance.base_size_id: коэффициент базового размера должен быть равен 1")
	return errors
