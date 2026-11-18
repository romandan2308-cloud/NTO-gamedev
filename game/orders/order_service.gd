class_name OrderService
extends RefCounted

signal changed

const BOARD_IDS: Array[StringName] = [&"board_1", &"board_2"]

# Снимки не содержат Resource: изменение каталога или результата чтения
# не меняет принятый заказ.
var _orders: Dictionary[StringName, Dictionary] = {}
var _boards: Dictionary[StringName, StringName] = {}
var _dish_orders: Dictionary[StringName, bool] = {}
var _closed: bool = false
var last_error: String = ""


func create_order(order_id: StringName, catalog: GameDataCatalog, size_id: StringName, ingredient_ids: Array[StringName], roast: StringName = &"normal") -> bool:
	if _closed: return _reject("Смена завершена")
	if order_id.is_empty() or _orders.has(order_id):
		return _reject("Нужен новый непустой номер заказа")
	if catalog == null or not catalog.validation_errors().is_empty():
		return _reject("Некорректный каталог")
	var size: PortionSizeDefinition = catalog.find_size(size_id)
	if size == null or roast not in [&"normal", &"crispy"]:
		return _reject("Неизвестный размер или поджарка")
	var lines: Array[Dictionary] = []
	var seen: Dictionary[StringName, bool] = {}
	var counts: Dictionary = {"meat": 0, "lavash": 0, "sauce": 0, "addon": 0}
	var filling_price: float = 0.0
	var lavash_price: float = 0.0
	for id: StringName in ingredient_ids:
		var ingredient: IngredientDefinition = catalog.find_ingredient(id)
		if ingredient == null or seen.has(id):
			return _reject("Неизвестный или повторный продукт")
		seen[id] = true
		counts[ingredient.category] += 1
		var multiplier: float = 1.0 if ingredient.category == "lavash" else size.multiplier.value
		var amount: float = ingredient.base_amount.value * multiplier
		if not is_finite(amount):
			return _reject("Норма вышла за числовой диапазон")
		lines.append({"id": id, "name": ingredient.display_name, "amount": amount,
			"unit": "лист" if ingredient.category == "lavash" else "ед."})
		if ingredient.category == "lavash":
			lavash_price += ingredient.price_addition.value
		else:
			filling_price += ingredient.price_addition.value
	# Пустые категории допустимы для будущего сокращённого меню (дизайн §3).
	if lines.is_empty() or counts.meat > 1 or counts.lavash > 1 or counts.sauce > 1:
		return _reject("Некорректный состав заказа")
	var price: float = roundf(catalog.balance.base_work_price.value + lavash_price + size.multiplier.value * filling_price)
	if not is_finite(price):
		return _reject("Цена вышла за числовой диапазон")
	_orders[order_id] = {"id": order_id, "size_id": size_id, "size_name": size.display_name,
		"size_multiplier": size.multiplier.value,
		"lines": lines, "roast": roast, "price": price, "state": "active",
		"rating": null, "board_id": &"", "arrived_at": 0.0, "patience_seconds": 120.0, "guest_type": &"normal"}
	last_error = ""
	_assign_waiting()
	return true


func snapshot(order_id: StringName) -> Dictionary:
	return _orders.get(order_id, {}).duplicate(true)


func snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for order: Dictionary in _orders.values():
		result.append(order.duplicate(true))
	return result


func configure_guest(order_id: StringName, arrived_at: float, patience: float, guest_type: StringName = &"normal") -> bool:
	if _closed: return _reject("Смена завершена")
	if not _orders.has(order_id) or _orders[order_id].has("guest_configured") or not is_finite(arrived_at) or arrived_at < 0.0 or not is_finite(patience) or patience <= 30.0:
		return _reject("Некорректные параметры гостя")
	_orders[order_id].arrived_at = arrived_at
	_orders[order_id].patience_seconds = patience
	_orders[order_id].guest_type = guest_type
	_orders[order_id]["guest_configured"] = true
	return true


func board_order(board_id: StringName) -> StringName:
	return _boards.get(board_id, &"")


# Empty boards receive the oldest active orders that do not already have a dish.
func _assign_waiting() -> void:
	if _closed:
		return
	var free: Array[StringName] = []
	for board: StringName in BOARD_IDS:
		if not _boards.has(board):
			free.append(board)
	for order: Dictionary in _orders.values():
		if free.is_empty():
			break
		if order.state != "active" or not StringName(order.board_id).is_empty() or has_dish(order.id):
			continue
		var board: StringName = free.pop_front()
		order.board_id = board
		_boards[board] = order.id
	changed.emit()


func cancel(order_id: StringName) -> bool:
	if _closed: return _reject("Смена завершена")
	if not _orders.has(order_id):
		return _reject("Неизвестный заказ")
	if _orders[order_id].state == "served":
		return _reject("Выданный заказ нельзя отменить")
	# Повтор не создаёт ни второй оценки, ни финансовой операции.
	_orders[order_id].state = "cancelled"
	_orders[order_id].rating = 0.0
	if not has_dish(order_id):
		_release_board(order_id)
	last_error = ""
	_assign_waiting()
	return true


func complete(order_id: StringName, rating: float) -> bool:
	if _closed: return _reject("Смена завершена")
	if not _orders.has(order_id) or _orders[order_id].state != "active":
		return _reject("Выдать можно только активный заказ")
	if not is_finite(rating) or rating < 0.0 or rating > 100.0:
		return _reject("Некорректная оценка выдачи")
	var order: Dictionary = _orders[order_id]
	_release_board(order_id)
	order.state = "served"
	_dish_orders.erase(order_id)
	order.rating = rating
	last_error = ""
	_assign_waiting()
	return true


func has_dish(order_id: StringName) -> bool:
	return _dish_orders.has(order_id)


func _set_dish(order_id: StringName, present: bool) -> void:
	if present:
		_dish_orders[order_id] = true
	else:
		_dish_orders.erase(order_id)


func _reject(message: String) -> bool:
	last_error = message
	return false


# Только протокол физического местоположения существующего блюда.
func _release_board(order_id: StringName) -> void:
	if not _orders.has(order_id):
		return
	var board: StringName = _orders[order_id].board_id
	if _boards.get(board, &"") == order_id:
		_boards.erase(board)
	_orders[order_id].board_id = &""


func _relocate_board(order_id: StringName, board_id: StringName) -> bool:
	if _closed: return _reject("Смена завершена")
	if not _orders.has(order_id) or _orders[order_id].state == "served" or board_id not in BOARD_IDS:
		return _reject("Недопустимая доска для блюда")
	var reserved: StringName = board_order(board_id)
	if reserved != &"" and reserved != order_id:
		if has_dish(reserved):
			return _reject("На доске уже есть блюдо")
		_release_board(reserved)
	_release_board(order_id)
	_boards[board_id] = order_id
	_orders[order_id].board_id = board_id
	return true

func close() -> void:
	_closed = true
