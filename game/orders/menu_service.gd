class_name MenuService
extends RefCounted

var _enabled: Dictionary[StringName, bool] = {}
var _catalog: GameDataCatalog
var last_error: String = ""


func _init(catalog: GameDataCatalog) -> void:
	_catalog = catalog
	for ingredient: IngredientDefinition in catalog.ingredients:
		_enabled[ingredient.id] = true


func enabled(id: StringName) -> bool:
	return _enabled.get(id, false)


func set_enabled(id: StringName, value: bool) -> bool:
	if not _enabled.has(id) or (not value and id in [&"plain_lavash", &"mystery_filling"]):
		last_error = "Обычный лаваш и таинственная начинка всегда в меню"
		return false
	_enabled[id] = value
	last_error = ""
	return true


func category(category_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for ingredient: IngredientDefinition in _catalog.ingredients:
		if ingredient.category == String(category_id) and enabled(ingredient.id):
			ids.append(ingredient.id)
	return ids
