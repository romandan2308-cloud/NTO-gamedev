class_name PhoneService
extends RefCounted

signal answered

const RULES: PhoneRules = preload("res://data/balance/phone_rules.tres")
var state: StringName = &"idle"
var delivery_status: String = "Поставка ожидается"
var triggered_at: float = -1.0
var answered_at: float = -1.0
var _events: Array[Dictionary] = []

func advance(now: float, served: int) -> void:
	if not is_finite(now) or now < 0.0: return
	if state == &"idle" and (now >= RULES.trigger_seconds or served >= RULES.trigger_orders):
		state = &"ringing"
		triggered_at = minf(now, RULES.trigger_seconds)
		_events.append({"kind": "ring", "time": triggered_at})
	if state == &"ringing" and now >= triggered_at + RULES.auto_answer_seconds:
		answer(triggered_at + RULES.auto_answer_seconds, true)
	var ends_at: float = answered_at + RULES.supplier_audio.get_length()
	if state == &"talking" and now >= ends_at:
		state = &"complete"
		_events.append({"kind": "complete", "time": ends_at})

func answer(now: float, automatic: bool = false) -> bool:
	if state != &"ringing" or not is_finite(now) or now < triggered_at: return false
	state = &"talking"
	answered_at = now
	delivery_status = "Поставка после закрытия"
	_events.append({"kind": "answer", "time": now, "automatic": automatic})
	answered.emit()
	return true

func events() -> Array[Dictionary]:
	return _events.duplicate(true)
