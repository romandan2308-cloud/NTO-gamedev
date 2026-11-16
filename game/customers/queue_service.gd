class_name QueueService
extends RefCounted

const RULES: FlowRules = preload("res://data/balance/flow_rules.tres")
var _orders: OrderService
var _generator: OrderGenerator
var _started: bool = false
var _time: float = 0.0
var _next_due: float = 0.0
var _full: bool = false
var _events: Array[Dictionary] = []


func _init(orders: OrderService, generator: OrderGenerator) -> void:
	_orders = orders
	_generator = generator


func active() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for order: Dictionary in _orders.snapshots():
		if order.state == "active":
			list.append(order)
	return list


func events() -> Array[Dictionary]:
	return _events.duplicate(true)


func start() -> void:
	if _started:
		return
	_started = true
	advance(0.0)


func advance(now: float) -> void:
	if not _started or not is_finite(now) or now < _time:
		return
	_time = now
	if _full:
		if active().size() < RULES.capacity:
			_full = false
			_next_due = now + RULES.base_interval
		return
	while now >= _next_due:
		if active().size() >= RULES.capacity:
			_full = true
			return
		var order: Dictionary = _generator.generate()
		if order.is_empty():
			return
		_orders.configure_guest(order.id, _next_due, RULES.patience)
		_events.append({"kind": "arrival", "id": order.id, "time": _next_due})
		_next_due += RULES.base_interval
		if active().size() >= RULES.capacity:
			_full = true
			return
