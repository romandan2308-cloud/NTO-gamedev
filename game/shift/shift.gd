class_name ShiftController
extends Node3D

const MAIN_MENU_PATH: String = "res://game/ui/main_menu.tscn"
const TIMING: ShiftTimingDefinition = preload("res://data/balance/shift_timing.tres")

var session: ShiftSession
var _owns_tree_pause: bool = false

@onready var _world: Node3D = $World
@onready var _clock_label: Label = $Overlay/Margin/Controls/Clock
@onready var _status_label: Label = $Overlay/Margin/Controls/Status
@onready var _start_button: Button = $Overlay/Margin/Controls/StartShiftButton
@onready var _pause_button: Button = $Overlay/Margin/Controls/PauseButton
@onready var _pause_screen: Control = $Overlay/PauseScreen


func _ready() -> void:
	var errors: PackedStringArray = TIMING.validation_errors()
	if not errors.is_empty():
		push_error("Некорректные параметры смены: %s" % "; ".join(errors))
		_status_label.text = "Не удалось открыть смену"
		_start_button.disabled = true
		_pause_button.disabled = true
		return
	session = ShiftSession.new(TIMING)
	session.phase_changed.connect(_on_phase_changed)
	session.pause_changed.connect(_on_pause_changed)
	session.simulation_advanced.connect(_on_simulation_advanced)
	session.prepare_shift()


func _process(delta: float) -> void:
	if session != null:
		session.advance(delta)


func _exit_tree() -> void:
	if _owns_tree_pause:
		get_tree().paused = false


func _on_start_shift_pressed() -> void:
	if session != null:
		session.start_shift()


func _on_pause_pressed() -> void:
	if session != null:
		session.pause()


func _on_resume_pressed() -> void:
	if session != null:
		session.resume()


func _on_phase_changed(_phase: ShiftSession.Phase) -> void:
	var labels: Dictionary = {
		ShiftSession.Phase.MENU: "Главное меню",
		ShiftSession.Phase.TUTORIAL: "Обучение",
		ShiftSession.Phase.READY: "Подготовка к смене",
		ShiftSession.Phase.SHIFT: "Смена идёт",
		ShiftSession.Phase.CLOSING: "Приём новых гостей закрыт",
		ShiftSession.Phase.REPORT: "Смена завершена",
	}
	_status_label.text = labels[session.phase]
	_start_button.visible = session.phase == ShiftSession.Phase.READY
	_pause_button.visible = session.can_pause
	_update_clock()
	_sync_tree_pause()


func _on_simulation_advanced(_delta: float, _elapsed: float) -> void:
	_update_clock()


func _on_pause_changed(paused: bool) -> void:
	_world.visible = not paused
	_pause_screen.visible = paused
	_sync_tree_pause()


func _sync_tree_pause() -> void:
	var should_pause: bool = session.clock.paused or session.phase == ShiftSession.Phase.REPORT
	if should_pause:
		_owns_tree_pause = true
		get_tree().paused = true
	elif _owns_tree_pause:
		get_tree().paused = false
		_owns_tree_pause = false


func _update_clock() -> void:
	_clock_label.text = "Смена: %s / %s" % [_format_time(session.shift_elapsed_seconds), _format_time(session.duration_seconds)]


func _format_time(seconds: float) -> String:
	var whole_seconds: int = floori(seconds)
	return "%02d:%02d" % [floori(whole_seconds / 60.0), whole_seconds % 60]


func _on_back_pressed() -> void:
	if session != null:
		session.return_to_menu()
	var error: Error = get_tree().change_scene_to_file(MAIN_MENU_PATH)
	if error != OK:
		push_error("Не удалось открыть главное меню: %s" % error_string(error))
