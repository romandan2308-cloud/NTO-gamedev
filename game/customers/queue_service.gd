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
var _approach: Dictionary = {}
var _entry_delayed: bool = false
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


func approaching() -> Dictionary:
	if _approach.is_empty():
		return {}
	var progress: float = clampf((_time - _approach.started_at) / rules.approach_seconds, 0.0, 1.0)
	return {"guest_type": _approach.guest_type, "started_at": _approach.started_at,
		"reaches_at": _approach.reaches_at, "slot": _approach.slot, "appearance_index": _arrivals, "progress": progress}


func advance(now: float, doorway_busy: bool = false) -> void:
	if not _started or not is_finite(now) or now < _time or _closed:
		return
	_time = now
	var successes: int = 0
	for order: Dictionary in _orders.snapshots():
		if order.state == "served" and order.rating >= rules.success_score:
			successes += 1
	var desired: float = rules.fast_interval if successes >= rules.fast_successes else rules.middle_interval if successes >= rules.middle_successes else rules.base_interval
	if desired != _interval:
		_interval = desired
		_events.append({"kind": "interval", "time": now, "interval": _interval})
	var count: int = active().size()
	if _full and count < rules.capacity:
		_full = false
		_next_due = maxf(now, _next_due)
	while count < rules.capacity:
		if _approach.is_empty():
			if now < _next_due or _next_due + rules.approach_seconds >= rules.close_after:
				break
			if doorway_busy:
				_entry_delayed = true
				break
			var start_at: float = now if _entry_delayed else _next_due
			if start_at + rules.approach_seconds >= rules.close_after:
				break
			_entry_delayed = false
			_approach = {"guest_type": _next_profile(), "started_at": start_at,
				"reaches_at": start_at + rules.approach_seconds, "slot": count}
		if now < _approach.reaches_at:
			break
		var profile: StringName = _approach.guest_type
		var order: Dictionary = _generator.generate(&"crispy" if profile == &"crispy" else &"")
		if order.is_empty():
			break
		_arrivals += 1
		_orders.configure_guest(order.id, _approach.reaches_at, GUESTS.profiles[profile].patience, profile)
		_events.append({"kind": "arrival", "id": order.id, "time": _approach.reaches_at})
		_next_due = _approach.started_at + _interval
		_approach.clear()
		count += 1
	_full = count >= rules.capacity
	_mark_closed(now)


func _next_profile() -> StringName:
	for type: StringName in GUESTS.profiles:
		if GUESTS.profiles[type].position == _arrivals + 1:
			return type
	return &"normal"


func _mark_closed(now: float) -> void:
	if now >= rules.close_after and not _closed:
		_closed = true
		_approach.clear()
		_events.append({"kind": "closed", "time": rules.close_after})
