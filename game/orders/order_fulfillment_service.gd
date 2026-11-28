class_name OrderFulfillmentService
extends RefCounted

signal grill_ready(order_id: StringName)
signal dish_served(order_id: StringName)
signal dish_fell(order_id: StringName)

var _grill_modes: Dictionary[StringName, StringName] = {&"grill_1": &"normal", &"grill_2": &"crispy"}

func grill_mode(slot: StringName) -> StringName:
	return _grill_modes.get(slot, &"")

func set_grill_mode(slot: StringName, mode: StringName) -> bool:
	if _closed: return _reject("Смена завершена")
	if not _grill_modes.has(slot) or mode not in [&"normal", &"crispy"] or _occupied(slot):
		return _reject("Режим можно менять только на пустом гриле")
	_grill_modes[slot] = mode
	last_error = ""
	return true

var last_error: String = ""
var _orders: OrderService
var _preparation: PreparationService
var _economy: EconomyService
var _dishes: Dictionary[StringName, DishModel] = {}
var _results: Dictionary[StringName, Dictionary] = {}
var _categories: Dictionary[StringName, StringName] = {}
var _names: Dictionary[StringName, String] = {}
var _elapsed: float = 0.0
var _closed: bool = false
var discarded_cost: float = 0.0
var spoiled_cost: float = 0.0
var removed_cost: float = 0.0
var _held_order: StringName = &""
const SLOTS: Array[StringName] = [&"board_1", &"board_2", &"grill_1", &"grill_2", &"delivery_1", &"delivery_2"]
const DELIVERY_SLOTS: Array[StringName] = [&"delivery_1", &"delivery_2"]
var held_order: StringName:
	get:
		return _held_order
const FOLD_EDGES: Array[StringName] = [&"left", &"right", &"bottom", &"roll"]
var elapsed: float:
	get:
		return _elapsed


func _init(orders: OrderService, preparation: PreparationService, economy: EconomyService, catalog: GameDataCatalog) -> void:
	_orders = orders
	_preparation = preparation
	_economy = economy
	for ingredient: IngredientDefinition in catalog.ingredients:
		_categories[ingredient.id] = StringName(ingredient.category)
		_names[ingredient.id] = ingredient.display_name


func dish(order_id: StringName) -> Dictionary:
	var model: DishModel = _find(order_id)
	return model.snapshot() if model != null else {}


func for_board(board_id: StringName) -> Dictionary:
	for model: DishModel in _dishes.values():
		if model.origin_board == board_id:
			return model.snapshot()
	return {}


func result(order_id: StringName) -> Dictionary:
	return _results.get(order_id, {}).duplicate(true)


func ingredient_name(id: StringName) -> String:
	return _names.get(id, String(id))


func fold_edge(order_id: StringName, edge: StringName) -> bool:
	var model: DishModel = _active_dish(order_id)
	if model == null:
		return false
	if model.location_id not in [&"board_1", &"board_2"] or model.readiness != DishModel.Readiness.ASSEMBLING or model.fold_remaining > 0.0 or model.fold_step >= FOLD_EDGES.size():
		return _reject("Дождитесь окончания сгиба")
	if edge != FOLD_EDGES[model.fold_step]:
		return _reject("Сначала %s край" % {&"left": "левый", &"right": "правый", &"bottom": "нижний", &"roll": "заключительный"}[FOLD_EDGES[model.fold_step]])
	model.fold_remaining = DishModel.GEOMETRY.fold_seconds
	last_error = ""
	return true


func unfold(order_id: StringName) -> bool:
	var model: DishModel = _active_dish(order_id)
	if model == null:
		return false
	if model.heat_seconds > 0.0 or model.location_id not in [&"board_1", &"board_2"]:
		return _reject("Разворачивать можно на доске до начала нагрева")
	if not model.can_unfold():
		return _reject("Лаваш уже развёрнут")
	model.fold_step = 0
	model.fold_remaining = 0.0
	model.impact_bend = Vector2.ZERO
	model.readiness = DishModel.Readiness.ASSEMBLING
	model.untidy_fold = false
	last_error = ""
	return true


func all_dishes() -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	for model: DishModel in _all_models():
		snapshots.append(model.snapshot())
	return snapshots


func at_slot(slot: StringName) -> Dictionary:
	for model: DishModel in _all_models():
		if model.location_id == slot:
			return model.snapshot()
	return {}


func pickup(order_id: StringName) -> bool:
	if _closed: return false
	if not _held_order.is_empty():
		return _reject("В руках уже есть блюдо")
	var model: DishModel = _find(order_id)
	if model == null or (model.location_id not in SLOTS and model.location_id not in [&"falling", &"floor"]):
		return _reject("Нет блюда для захвата")
	if model.fold_remaining > 0.0:
		return _reject("Дождитесь окончания текущего сгиба")
	if model.location_id in [&"grill_1", &"grill_2"]:
		model.cooling_started = true
		if not model.reached_target:
			model.seconds_since_removed = 0.0
	if model.location_id in [&"board_1", &"board_2"]:
		_dishes[order_id] = _preparation._detach_draft(model.location_id)
		_orders._release_board(order_id)
	if model.location_id in [&"falling", &"floor"]:
		# Подбор в воздухе не позволяет отменить уже начавшееся падение.
		register_fall(order_id, model.fall_sequence)
	model.location_id = &"held"
	_held_order = order_id
	last_error = ""
	_orders._assign_waiting()
	return true


func shake_held(fraction: float, direction: Vector2) -> Dictionary:
	if _closed or _held_order.is_empty() or not is_finite(fraction) or fraction <= 0.0:
		return {}
	var model: DishModel = _dishes[_held_order]
	if model.readiness != DishModel.Readiness.ASSEMBLING or model.occupied_cells == 0:
		return {}
	return model.shake_solids(clampf(fraction, 0.0, 1.0), direction)


func release_held(position: Vector3) -> bool:
	if _closed: return false
	if _held_order.is_empty() or not position.is_finite():
		return _reject("Нет переносимого блюда или недопустима точка отпускания")
	var model: DishModel = _dishes[_held_order]
	model.fall_sequence += 1
	model.floor_position = position
	model.location_id = &"falling"
	_held_order = &""
	last_error = ""
	return true


func register_fall(order_id: StringName, sequence: int) -> bool:
	if _closed: return false
	var model: DishModel = _find(order_id)
	if model == null or model.location_id not in [&"falling", &"floor"] or sequence != model.fall_sequence or sequence <= model.counted_fall_sequence:
		return false
	model.counted_fall_sequence = sequence
	model.falls += 1
	model.location_id = &"floor"
	dish_fell.emit(order_id)
	return true


func register_impact(order_id: StringName, sequence: int, edge: Vector2, speed: float) -> Dictionary:
	if not register_fall(order_id, sequence):
		return {}
	return _find(order_id).land_open_sheet(edge, speed)


func update_floor_pose(order_id: StringName, sequence: int, position: Vector3) -> bool:
	if _closed: return false
	var model: DishModel = _find(order_id)
	if model == null or model.location_id not in [&"falling", &"floor"] or model.fall_sequence != sequence or not position.is_finite():
		return false
	model.floor_position = position
	return true


func drop(slot: StringName) -> bool:
	if _closed: return false
	if _held_order.is_empty() or slot not in SLOTS:
		return _reject("Выберите свободную доску, гриль или поднос")
	var model: DishModel = _dishes[_held_order]
	if _occupied(slot):
		return _reject("Место занято; блюдо остаётся в руках")
	if slot in [&"grill_1", &"grill_2"] and (model.readiness != DishModel.Readiness.FOLDED or model.reached_target):
		return _reject("На гриль можно положить только свёрнутое недоготовленное блюдо")
	if slot in DELIVERY_SLOTS and model.readiness in [DishModel.Readiness.ASSEMBLING, DishModel.Readiness.BURNT]:
		return _reject("На выдачу нужно свёрнутое блюдо, которое не подгорело")
	if slot in [&"board_1", &"board_2"]:
		if not _orders._relocate_board(model.order_id, slot):
			return _reject(_orders.last_error)
		_preparation._attach_draft(slot, model)
		_dishes.erase(_held_order)
	if slot in [&"grill_1", &"grill_2"]:
		model.cooling_started = false
		model.seconds_since_removed = 0.0
	model.location_id = slot
	_held_order = &""
	last_error = ""
	_orders._assign_waiting()
	return true


func discard(order_id: StringName) -> bool:
	if _closed: return false
	var model: DishModel = _find(order_id)
	if model == null:
		return _reject("Нет блюда для выбрасывания")
	removed_cost += model.waste_cost
	if model.readiness == DishModel.Readiness.BURNT: spoiled_cost += model.paid_cost - model.waste_cost
	else: discarded_cost += model.paid_cost - model.waste_cost
	if model.location_id in [&"board_1", &"board_2"]:
		_preparation._detach_draft(model.location_id)
	_dishes.erase(order_id)
	_orders._release_board(order_id)
	_orders._set_dish(order_id, false)
	if _held_order == order_id:
		_held_order = &""
	last_error = ""
	_orders._assign_waiting()
	return true


func advance(delta: float, elapsed: float) -> void:
	if _closed: return
	if not is_finite(delta) or not is_finite(elapsed) or delta <= 0.0 or elapsed <= _elapsed:
		return
	var step: float = minf(delta, elapsed - _elapsed)
	_elapsed = elapsed
	# На доске сгиб анимируется тем же временем симуляции, что и гриль.
	for board: StringName in [&"board_1", &"board_2"]:
		var draft: DishModel = _preparation._dish(board)
		if draft == null or draft.fold_remaining <= 0.0:
			continue
		if _orders.snapshot(draft.order_id).state != "active":
			draft.fold_remaining = 0.0
			continue
		draft.fold_remaining = maxf(0.0, draft.fold_remaining - step)
		if draft.fold_remaining <= 1e-9:
			draft.fold_remaining = 0.0
			draft.fold_step += 1
			if draft.fold_step == FOLD_EDGES.size():
				draft.untidy_fold = draft.geometry().untidy
				draft.readiness = DishModel.Readiness.FOLDED
	for model: DishModel in _all_models():
		if model.location_id in [&"grill_1", &"grill_2"]:
			if model.readiness == DishModel.Readiness.BURNT:
				continue
			var rate: float = 1.0 if grill_mode(model.location_id) == &"normal" else 4.0 / 3.0
			var before: float = model.heat
			model.heat += step * rate
			model.heat_seconds += step
			if model.heat >= model.heat_target - 1e-9:
				var extra: float = step if model.reached_target else maxf(0.0, step - (model.heat_target - before) / rate)
				var first: bool = not model.reached_target
				model.reached_target = true
				model.seconds_after_ready += extra
				if model.seconds_after_ready >= SatisfactionModel.DEFAULT_RULES.burn_window.value - 1e-9:
					model.seconds_after_ready = maxf(model.seconds_after_ready, SatisfactionModel.DEFAULT_RULES.burn_window.value)
					model.readiness = DishModel.Readiness.BURNT
				else:
					model.readiness = DishModel.Readiness.COOKED
				if first:
					grill_ready.emit(model.order_id)
		elif model.cooling_started:
			model.seconds_since_removed += step
			var rules: SatisfactionRules = SatisfactionModel.DEFAULT_RULES
			for boundary: float in [rules.cooling_grace.value, rules.cooling_grace.value + rules.cooling_window.value]:
				if absf(model.seconds_since_removed - boundary) < 1e-9:
					model.seconds_since_removed = boundary


func serve(order_id: StringName) -> bool:
	var model: DishModel = _active_dish(order_id)
	if model == null:
		return false
	if model.location_id not in DELIVERY_SLOTS:
		return _reject("Положите свёрнутое блюдо в зону выдачи")
	return _serve(model)


func deliver_held(slot: StringName) -> bool:
	if slot not in DELIVERY_SLOTS or _held_order.is_empty():
		return _reject("Выберите поднос для блюда в руках")
	if _occupied(slot):
		return _reject("Поднос занят; блюдо остаётся в руках")
	var model: DishModel = _active_dish(_held_order)
	return model != null and _serve(model)


func _serve(model: DishModel) -> bool:
	if model.readiness in [DishModel.Readiness.ASSEMBLING, DishModel.Readiness.BURNT]:
		return _reject("На выдачу нужно свёрнутое блюдо, которое не подгорело")
	var order_id: StringName = model.order_id
	var order: Dictionary = _orders.snapshot(order_id)
	var sample := SatisfactionModel.Sample.new()
	for line: Dictionary in order.lines:
		sample.expected[line.id] = line.amount
	sample.actual = model.actual_amounts()
	sample.untidy_fold = model.untidy_fold
	sample.falls = model.falls
	for line: Dictionary in order.lines:
		if _categories[line.id] == &"sauce":
			sample.sauce_uniformity = model.sauce_coverage(line.id)
	sample.categories = _categories.duplicate()
	sample.heat_ratio = model.heat / model.heat_target
	sample.seconds_after_ready = model.seconds_after_ready
	sample.seconds_since_removed = model.seconds_since_removed
	sample.waited_seconds = maxf(0.0, _elapsed - float(order.arrived_at))
	sample.patience_seconds = order.patience_seconds
	sample.guest = SatisfactionModel.Guest.NEIGHBOUR if order.guest_type == &"neighbour" else SatisfactionModel.Guest.CRISPY_LOVER if order.guest_type == &"crispy" else SatisfactionModel.Guest.NORMAL
	var evaluation: SatisfactionModel.Result = SatisfactionModel.evaluate(sample)
	if not evaluation.is_valid() or not evaluation.can_serve:
		return _reject("Подгоревшее или некорректное блюдо выдать нельзя")
	# До этой точки нет мутаций. В синхронной команде нет сигналов между
	# записью оплаты и завершением проверенного активного заказа.
	var payment: EconomyService.Result = _economy.record_revenue(StringName("serve:%s" % order_id), order.price)
	if payment.status != EconomyService.Status.APPLIED:
		return _reject(payment.error if not payment.is_ok() else "Оплата заказа уже учтена")
	_results[order_id] = {"score": evaluation.score, "success": evaluation.success,
		"penalties": evaluation.penalties.duplicate(true), "reasons": evaluation.reasons.duplicate(true),
		"paid_cost": model.paid_cost, "waste_cost": model.waste_cost, "expected": sample.expected.duplicate(), "actual": sample.actual.duplicate(), "price": order.price}
	_dishes.erase(order_id)
	if _held_order == order_id:
		_held_order = &""
	_orders.complete(order_id, evaluation.score)
	last_error = ""
	dish_served.emit(order_id)
	return true


func _find(order_id: StringName) -> DishModel:
	if _dishes.has(order_id):
		return _dishes[order_id]
	var order: Dictionary = _orders.snapshot(order_id)
	var model: DishModel = _preparation._dish(order.board_id) if not order.is_empty() else null
	return model if model != null and model.order_id == order_id else null


func _active_dish(order_id: StringName) -> DishModel:
	if _closed: return null
	var order: Dictionary = _orders.snapshot(order_id)
	if order.is_empty() or order.state != "active":
		_reject("Нужен активный неоплаченный заказ")
		return null
	var model: DishModel = _find(order_id)
	if model == null:
		_reject("Сначала положите лаваш и соберите блюдо")
	return model


func _all_models() -> Array[DishModel]:
	var models: Array[DishModel] = []
	for model: DishModel in _dishes.values():
		models.append(model)
	for board: StringName in [&"board_1", &"board_2"]:
		var model: DishModel = _preparation._dish(board)
		if model != null:
			models.append(model)
	return models


func _occupied(location_id: StringName) -> bool:
	return not at_slot(location_id).is_empty()


func _reject(message: String) -> bool:
	last_error = message
	return false

func close() -> void:
	_closed = true
