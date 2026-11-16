class_name QueueService
extends RefCounted

const RULES: FlowRules = preload("res://data/balance/flow_rules.tres")
const GUESTS: GuestRules = preload("res://data/balance/guest_rules.tres")
var _orders: OrderService
var _generator: OrderGenerator
var _started: bool = false
var _time: float = 0.0
var _next_due: float = 0.0
var _full: bool = false
var _events: Array[Dictionary] = []
var _interval: float
var _closed: bool = false
var _arrivals: int = 0
var rules: FlowRules
var next_due: float:
	get: return _next_due
var interval: float:
	get: return _interval


func _init(orders: OrderService, generator: OrderGenerator, config: FlowRules = RULES) -> void:
	_orders = orders
	_generator = generator
	rules = config
	_interval = rules.base_interval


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
	if _closed: return
	var successes: int = 0
	for order: Dictionary in _orders.snapshots():
		if order.state == "served" and order.rating >= rules.success_score:
			successes += 1
	var desired: float = rules.fast_interval if successes >= rules.fast_successes else rules.middle_interval if successes >= rules.middle_successes else rules.base_interval
	if desired != _interval:
		_interval = desired
		_events.append({"kind": "interval", "time": now, "interval": _interval})
	if _full:
		if active().size() < rules.capacity:
			_full = false
			_next_due = now + _interval
		_mark_closed(now)
		return
	while now >= _next_due and _next_due < rules.close_after:
		if active().size() >= rules.capacity:
			_full = true
			_mark_closed(now)
			return
		var guest_type: StringName = &"normal"
		var guests: GuestRules = GUESTS
		for type: StringName in guests.profiles:
			if guests.profiles[type].position == _arrivals + 1:
				guest_type = type
		var order: Dictionary = _generator.generate(&"crispy" if guest_type == &"crispy" else &"")
		if order.is_empty():
			return
		_arrivals += 1
		_orders.configure_guest(order.id, _next_due, guests.profiles[guest_type].patience, guest_type)
		_events.append({"kind": "arrival", "id": order.id, "time": _next_due})
		_next_due += _interval
		if active().size() >= rules.capacity:
			_full = true
			_mark_closed(now)
			return
	_mark_closed(now)


func _mark_closed(now: float) -> void:
	if now >= rules.close_after and not _closed:
		_closed = true
		_events.append({"kind": "closed", "time": rules.close_after})
