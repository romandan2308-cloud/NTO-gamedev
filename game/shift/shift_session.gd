class_name ShiftSession
extends RefCounted

enum Phase { MENU, TUTORIAL, READY, SHIFT, CLOSING, REPORT }

signal phase_changed(phase: Phase)
signal pause_changed(paused: bool)
signal simulation_advanced(delta_seconds: float, elapsed_seconds: float)

var _phase: Phase = Phase.MENU
var _clock := GameClock.new()
var _close_after: float
var _finish_after: float

var phase: Phase:
	get:
		return _phase

var clock: GameClock:
	get:
		return _clock

var shift_elapsed_seconds: float:
	get:
		return _clock.elapsed_seconds if _phase in [Phase.SHIFT, Phase.CLOSING, Phase.REPORT] else 0.0

var duration_seconds: float:
	get:
		return _finish_after

var can_pause: bool:
	get:
		return _phase in [Phase.TUTORIAL, Phase.SHIFT, Phase.CLOSING]

var admission_open: bool:
	get:
		return _phase == Phase.SHIFT and not _clock.paused


func _init(timing: ShiftTimingDefinition) -> void:
	assert(timing != null and timing.validation_errors().is_empty(), "Invalid shift timing")
	_close_after = timing.close_after.value
	_finish_after = timing.finish_after.value


func prepare_shift() -> bool:
	if _phase != Phase.MENU:
		return false
	_clock.reset()
	_set_phase(Phase.READY)
	return true


func begin_tutorial() -> bool:
	if _phase != Phase.MENU:
		return false
	_clock.reset()
	_clock.start()
	_set_phase(Phase.TUTORIAL)
	return true


func finish_tutorial() -> bool:
	if _phase != Phase.TUTORIAL or _clock.paused:
		return false
	_clock.reset()
	_set_phase(Phase.READY)
	return true


func start_shift() -> bool:
	if _phase != Phase.READY:
		return false
	_clock.reset()
	_clock.start()
	_set_phase(Phase.SHIFT)
	return true


func pause() -> bool:
	if not can_pause or not _clock.pause():
		return false
	pause_changed.emit(true)
	return true


func resume() -> bool:
	if not can_pause or not _clock.resume():
		return false
	pause_changed.emit(false)
	return true


func advance(delta_seconds: float) -> float:
	if not can_pause or _clock.paused or not is_finite(delta_seconds) or delta_seconds <= 0.0:
		return 0.0
	var step: float = delta_seconds
	if _phase != Phase.TUTORIAL:
		step = minf(step, maxf(0.0, _finish_after - _clock.elapsed_seconds))
	var applied: float = _clock.advance(step)
	if applied == 0.0:
		return 0.0
	if _phase == Phase.SHIFT and _clock.elapsed_seconds >= _close_after:
		_set_phase(Phase.CLOSING)
	simulation_advanced.emit(applied, _clock.elapsed_seconds)
	if _phase != Phase.TUTORIAL and _clock.elapsed_seconds >= _finish_after:
		_clock.stop()
		_set_phase(Phase.REPORT)
	return applied


func return_to_menu() -> void:
	var was_paused: bool = _clock.paused
	_clock.reset()
	_set_phase(Phase.MENU)
	if was_paused:
		pause_changed.emit(false)


func _set_phase(value: Phase) -> void:
	if _phase != value:
		_phase = value
		phase_changed.emit(value)
