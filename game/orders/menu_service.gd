class_name MenuService
extends RefCounted

var _catalog: GameDataCatalog
var _inventory: InventoryService


func _init(catalog: GameDataCatalog, inventory: InventoryService) -> void:
	_catalog = catalog
	_inventory = inventory


func category(category_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for ingredient: IngredientDefinition in _catalog.ingredients:
		if ingredient.category == String(category_id) and _inventory.has_stock(ingredient.id):
			ids.append(ingredient.id)
	return ids
