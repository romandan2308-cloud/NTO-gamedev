class_name PreparationService
extends RefCounted

const MEAT_ID: StringName = &"chicken"
const COLUMNS: int = 9
const ROWS: int = 7
const LAVASH_SIZE: Vector2 = Vector2(1.24, 0.74)

var dirt := SurfaceDirt.new()
var recycling: RecyclingService
var last_error: String = ""
var _orders: OrderService
var _inventory: InventoryService
var _drafts: Dictionary[StringName, DishModel] = {}
var _sequence: int = 0
var _sources: Dictionary[StringName, Dictionary] = {}
var _closed: bool = false
var spill_cost: float = 0.0
var _base_amount: float


func _init(orders: OrderService, inventory: InventoryService, catalog: GameDataCatalog) -> void:
	_orders = orders
	_inventory = inventory
	recycling = RecyclingService.new(dirt, inventory, catalog)
	_base_amount = catalog.find_ingredient(MEAT_ID).base_amount.value
	for ingredient: IngredientDefinition in catalog.ingredients:
		var seconds: float = catalog.balance.sauce_application_seconds.value if ingredient.category == "sauce" else catalog.balance.ingredient_application_seconds.value
		_sources[ingredient.id] = {"category": StringName(ingredient.category), "base_amount": ingredient.base_amount.value,
			"rate": ingredient.base_amount.value / seconds, "name": ingredient.display_name}


func draft(board_id: StringName) -> Dictionary:
	return _drafts[board_id].snapshot() if _drafts.has(board_id) else {}


# Внутренний протокол передачи единственной модели в OrderFulfillmentService.
func _dish(board_id: StringName) -> DishModel:
	return _drafts.get(board_id)


func _detach_draft(board_id: StringName) -> DishModel:
	var dish: DishModel = _drafts.get(board_id)
	_drafts.erase(board_id)
	return dish


func _attach_draft(board_id: StringName, dish: DishModel) -> void:
	assert(not _drafts.has(board_id))
	_drafts[board_id] = dish


func place_lavash(board_id: StringName, ingredient_id: StringName) -> bool:
	if dirt.blocked:
		_reject("Сначала уберите стол")
		return false
	var order: Dictionary = _active_order(board_id)
	if order.is_empty():
		return false
	if _drafts.has(board_id):
		return _reject("На доске уже лежит лаваш")
	if _orders.has_dish(order.id):
		return _reject("У заказа уже есть блюдо")
	var stock: Dictionary = _inventory.stock(ingredient_id)
	if stock.is_empty() or stock["unit"] != &"sheet":
		return _reject("Выберите лаваш")
	_sequence += 1
	var used: EconomyService.Result = _inventory.consume(StringName("prep:lavash:%s:%s:%d" % [order.id, board_id, _sequence]), ingredient_id, 1.0)
	if used.status != EconomyService.Status.APPLIED:
		return _reject(used.error if not used.is_ok() else "Лист уже учтён")
	_drafts[board_id] = DishModel.new(StringName("dish:%d" % _sequence), order, board_id, ingredient_id, _base_amount * order.size_multiplier)
	_drafts[board_id].paid_cost = used.entry.expense
	_orders._set_dish(order.id, true)
	last_error = ""
	return true


func apply_meat(operation_id: StringName, board_id: StringName, position: Vector2, seconds: float) -> float:
	return apply_ingredient(operation_id, board_id, MEAT_ID, position, seconds)


func can_apply(ingredient_id: StringName) -> bool:
	return _sources.has(ingredient_id) and _sources[ingredient_id].category in [&"meat", &"addon", &"sauce"]


func source(ingredient_id: StringName) -> Dictionary:
	return _sources.get(ingredient_id, {}).duplicate(true)


func apply_ingredient(operation_id: StringName, board_id: StringName, ingredient_id: StringName, position: Vector2, seconds: float) -> float:
	if dirt.blocked:
		_reject("Сначала уберите стол")
		return 0.0
	if not can_apply(ingredient_id):
		_reject("Этот продукт пока не наносится")
		return 0.0
	last_error = ""
	if not position.is_finite() or position.x < 0.0 or position.x > 1.0 or position.y < 0.0 or position.y > 1.0 or not is_finite(seconds) or seconds <= 0.0:
		_reject("Наносите внутри лаваша с положительным временем")
		return 0.0
	var order: Dictionary = _active_order(board_id)
	if order.is_empty():
		return 0.0
	if not _drafts.has(board_id) or _drafts[board_id].order_id != order.id:
		_reject("Сначала положите лаваш на доску")
		return 0.0
	if _drafts[board_id].readiness != DishModel.Readiness.ASSEMBLING or _drafts[board_id].fold_step > 0 or _drafts[board_id].fold_remaining > 0.0:
		_reject("Свёрнутое блюдо не принимает начинку")
		return 0.0
	var used: EconomyService.Result = _inventory.consume(operation_id, ingredient_id, _sources[ingredient_id].rate * seconds)
	if not used.is_ok():
		_reject(used.error)
		return 0.0
	# Повтор финансовой операции не создаёт вторую порцию.
	if used.status != EconomyService.Status.APPLIED:
		return 0.0
	var cell: int = mini(floori(position.y * ROWS), ROWS - 1) * COLUMNS + mini(floori(position.x * COLUMNS), COLUMNS - 1)
	_drafts[board_id].add_amount(ingredient_id, _sources[ingredient_id].category, cell, used.entry.amount, used.entry.expense)
	return used.entry.amount


func _active_order(board_id: StringName) -> Dictionary:
	if _closed:
		_reject("Смена завершена")
		return {}
	var id: StringName = _orders.board_order(board_id)
	var order: Dictionary = _orders.snapshot(id)
	if order.is_empty() or order.state != "active":
		_reject("Привяжите активный заказ к доске через чек")
		return {}
	return order


func move_filling(board_id: StringName, source: Vector2, target: Vector2, amount: float) -> float:
	return _edit_filling(board_id, source, target, amount, false)


func remove_filling(board_id: StringName, source: Vector2, amount: float) -> float:
	return _edit_filling(board_id, source, source, amount, true)


func _edit_filling(board_id: StringName, source: Vector2, target: Vector2, amount: float, remove: bool) -> float:
	if dirt.blocked:
		_reject("Сначала уберите стол")
		return 0.0
	last_error = ""
	if not source.is_finite() or not target.is_finite() or not Rect2(Vector2.ZERO, Vector2.ONE).has_point(source) or not Rect2(Vector2.ZERO, Vector2.ONE).has_point(target) or not is_finite(amount) or amount <= 0.0:
		_reject("Лопатка работает внутри лаваша с положительным количеством")
		return 0.0
	if _active_order(board_id).is_empty() or not _drafts.has(board_id):
		return 0.0
	var dish: DishModel = _drafts[board_id]
	if dish.readiness != DishModel.Readiness.ASSEMBLING or dish.fold_step > 0 or dish.fold_remaining > 0.0:
		_reject("Исправляйте начинку до сворачивания")
		return 0.0
	var from: int = floori(source.y * ROWS) * COLUMNS + floori(source.x * COLUMNS)
	var to: int = floori(target.y * ROWS) * COLUMNS + floori(target.x * COLUMNS)
	if from == to and not remove:
		return 0.0
	return dish.edit_solid(from, to, amount, remove)


func _reject(message: String) -> bool:
	last_error = message
	return false


func spill(operation_id: StringName, ingredient: StringName, position: Vector3, seconds: float) -> float:
	if _closed: return 0.0
	if dirt.blocked:
		_reject("Сначала уберите стол")
		return 0.0
	if not can_apply(ingredient) or not position.is_finite() or not is_finite(seconds) or seconds <= 0.0:
		return 0.0
	var used: EconomyService.Result = _inventory.consume(operation_id, ingredient, _sources[ingredient].rate * seconds)
	if used.status != EconomyService.Status.APPLIED:
		last_error = used.error
		return 0.0
	spill_cost += used.entry.expense
	dirt.deposit(ingredient, used.entry.amount, position)
	last_error = "Сначала уберите стол"
	return used.entry.amount

func close() -> void:
	_closed = true
