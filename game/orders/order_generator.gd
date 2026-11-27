class_name OrderGenerator
extends RefCounted

const RULES: GenerationRules = preload("res://data/balance/generation_rules.tres")
var _catalog: GameDataCatalog
var _orders: OrderService
var _menu: MenuService
var _rng := RandomNumberGenerator.new()
var _next_id: int = 1


func _init(catalog: GameDataCatalog, orders: OrderService, inventory: InventoryService, seed_value: int) -> void:
	_catalog = catalog
	_orders = orders
	_menu = MenuService.new(catalog, inventory)
	_rng.seed = seed_value


func generate(roast_override: StringName = &"") -> Dictionary:
	var rules: GenerationRules = RULES
	while not _orders.snapshot(StringName(str(_next_id))).is_empty():
		_next_id += 1
	var size_weights: Array = []
	for weight: float in rules.size_weights:
		size_weights.append(weight)
	var size_id: StringName = _weighted(rules.sizes, size_weights)
	var ingredients: Array[StringName] = []
	for category: StringName in [&"meat", &"lavash", &"sauce"]:
		var choices: Array[StringName] = _menu.category(category)
		if choices.is_empty():
			continue
		var weights: Array = []
		for id: StringName in choices:
			weights.append(rules.meat_weights[id] if category == &"meat" else rules.cheese_lavash_weight if id == &"cheese_lavash" else 1.0 - rules.cheese_lavash_weight if category == &"lavash" else 1.0)
		ingredients.append(_weighted(choices, weights))
	var addons: Array[StringName] = _menu.category(&"addon")
	for group: Array in [[&"cucumber", &"pickled_cucumber"], [&"fries", &"carrot"]]:
		var choices := addons.filter(func(ingredient: StringName) -> bool: return ingredient in group)
		if not choices.is_empty():
			ingredients.append(choices[_rng.randi_range(0, choices.size() - 1)])
	var id := StringName(str(_next_id))
	var roast: StringName = &"normal" if _rng.randi_range(0, 1) == 0 else &"crispy"
	if roast_override in [&"normal", &"crispy"]: roast = roast_override
	if not _orders.create_order(id, _catalog, size_id, ingredients, roast):
		return {}
	_next_id += 1
	return _orders.snapshot(id)


func _weighted(ids: Array[StringName], weights: Array) -> StringName:
	var total: float = 0.0
	for weight: float in weights:
		total += weight
	var cursor: float = _rng.randf() * total
	for index: int in range(ids.size()):
		cursor -= float(weights[index])
		if cursor < 0.0:
			return ids[index]
	return ids[-1]
