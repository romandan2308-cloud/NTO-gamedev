class_name GameClock
extends RefCounted

var _elapsed_seconds: float = 0.0
var _running: bool = false
var _paused: bool = false

var elapsed_seconds: float:
	get:
		return _elapsed_seconds

var running: bool:
	get:
		return _running

var paused: bool:
	get:
		return _paused


func start() -> bool:
	if _running:
		return false
	_running = true
	return true


func pause() -> bool:
	if not _running or _paused:
		return false
	_paused = true
	return true


func resume() -> bool:
	if not _running or not _paused:
		return false
	_paused = false
	return true


func stop() -> void:
	_running = false
	_paused = false


func reset() -> void:
	stop()
	_elapsed_seconds = 0.0


func advance(delta_seconds: float) -> float:
	if not _running or _paused or not is_finite(delta_seconds) or delta_seconds <= 0.0:
		return 0.0
	var next_time: float = _elapsed_seconds + delta_seconds
	if not is_finite(next_time):
		return 0.0
	_elapsed_seconds = next_time
	return delta_seconds
