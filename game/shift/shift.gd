class_name ShiftController
extends Node3D

const MAIN_MENU_PATH: String = "res://game/ui/main_menu.tscn"
const TIMING: ShiftTimingDefinition = preload("res://data/balance/shift_timing.tres")

var session: ShiftSession
var _owns_tree_pause: bool = false
var _previous_picking: bool = false

@onready var _world: Node3D = $World
@onready var _clock_label: Label = $Overlay/Margin/Controls/Clock
@onready var _status_label: Label = $Overlay/Margin/Controls/Status
@onready var _start_button: Button = $Overlay/Margin/Controls/StartShiftButton
@onready var _pause_button: Button = $Overlay/Margin/Controls/PauseButton
@onready var _pause_screen: Control = $Overlay/PauseScreen
@onready var _camera_rig: KitchenCameraRig = $World/CameraRig
@onready var _view_buttons: HBoxContainer = $Overlay/Navigation/Buttons
@onready var _view_caption: Label = $Overlay/Navigation/ViewName


func _ready() -> void:
	_previous_picking = get_viewport().physics_object_picking
	get_viewport().physics_object_picking = true
	_camera_rig.view_changed.connect(_on_view_changed)
	for child: Node in _view_buttons.get_children():
		var button := child as Button
		button.pressed.connect(_on_view_requested.bind(StringName(button.name)))
	for child: Node in $World/Kitchen.find_children("*", "Area3D", true, false):
		var area := child as KitchenFocusArea
		if area != null:
			area.focus_requested.connect(_on_view_requested)
	_on_view_changed(_camera_rig.current_view)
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
	get_viewport().physics_object_picking = _previous_picking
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
	_update_view_buttons()


func _on_simulation_advanced(_delta: float, _elapsed: float) -> void:
	_update_clock()


func _on_pause_changed(paused: bool) -> void:
	_world.visible = not paused
	_pause_screen.visible = paused
	_sync_tree_pause()
	_update_view_buttons()


func _on_view_requested(view_id: StringName) -> void:
	if session != null and (session.clock.paused or session.phase == ShiftSession.Phase.REPORT):
		return
	_camera_rig.select_view(view_id)


func _on_view_changed(view_id: StringName) -> void:
	_view_caption.text = _camera_rig.view_name(view_id)
	for child: Node in _view_buttons.get_children():
		var button := child as Button
		button.set_pressed_no_signal(StringName(button.name) == view_id)


func _update_view_buttons() -> void:
	var locked: bool = session.clock.paused or session.phase == ShiftSession.Phase.REPORT
	for child: Node in _view_buttons.get_children():
		(child as Button).disabled = locked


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
