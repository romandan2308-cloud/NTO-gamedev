class_name PhoneService
extends RefCounted
const RULES: PhoneRules = preload("res://data/balance/phone_rules.tres")
var state: StringName = &"idle"
var delivery_status: String = "Поставка ожидается"
var triggered_at: float = -1.0
var answered_at: float = -1.0
var _events: Array[Dictionary] = []

func advance(now: float, served: int, standalone: bool = true) -> void:
	if not standalone or not is_finite(now) or now < 0.0: return
	if state == &"idle" and (now >= RULES.trigger_seconds or served >= RULES.trigger_orders):
		state = &"ringing"
		triggered_at = minf(now, RULES.trigger_seconds)
		_events.append({"kind": "ring", "time": triggered_at})
	if state == &"ringing" and now >= triggered_at + RULES.auto_answer_seconds:
		answer(triggered_at + RULES.auto_answer_seconds, true)
	if state == &"talking" and now >= answered_at + RULES.dialogue_seconds:
		state = &"complete"
		_events.append({"kind": "complete", "time": answered_at + RULES.dialogue_seconds})

func answer(now: float, automatic: bool = false) -> bool:
	if state != &"ringing" or not is_finite(now) or now < triggered_at: return false
	state = &"talking"
	answered_at = now
	delivery_status = "Поставка после закрытия"
	_events.append({"kind": "answer", "time": now, "automatic": automatic})
	return true

func events() -> Array[Dictionary]:
	return _events.duplicate(true)
