class_name PhoneController
extends Node

const RING: AudioStream = preload("res://assets/audio/phone.wav")

var model := PhoneService.new()
var _shift: ShiftController
var _button: Button
var _banner: PanelContainer
var _label: Label
var _record: bool = false
var _sound: AudioStreamPlayer
var _rang: bool = false

func configure(shift: ShiftController) -> void:
	_shift = shift
	_button = Button.new()
	_button.name = "PhoneButton"
	_button.position = Vector2(24, 186)
	_button.size = Vector2(235, 44)
	shift.get_node("Overlay").add_child(_button)
	_button.pressed.connect(_answer)
	_banner = PanelContainer.new()
	_banner.name = "PhoneSubtitles"
	_banner.custom_minimum_size = Vector2(480, 0)
	_banner.add_theme_stylebox_override("panel", shift.get_node("Overlay/Margin").get_theme_stylebox("panel"))
	_label = Label.new()
	_label.custom_minimum_size.x = 448
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 17)
	_banner.add_child(_label)
	shift.get_node("Overlay").add_child(_banner)
	_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_banner.offset_left = -240.0
	_banner.offset_right = 240.0
	_banner.offset_top = -24.0
	_banner.offset_bottom = -24.0
	_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sound = AudioStreamPlayer.new()
	_sound.volume_db = -5.0
	add_child(_sound)
	model.answered.connect(_play_supplier)
	shift.session.simulation_advanced.connect(_advance)
	shift.session.phase_changed.connect(_on_phase_changed)
	shift.session.pause_changed.connect(func(_paused: bool) -> void: refresh())
	shift.receipt.modal_changed.connect(refresh)
	shift.fulfillment_panel.modal_changed.connect(refresh)
	shift.get_node("Overlay/HelpScreen").visibility_changed.connect(refresh)
	shift.interaction.world_pressed.connect(func(target: KitchenFocusArea, _position: Vector3) -> void:
		if target.station_id == &"phone": _answer())
	refresh()

func _advance(_delta: float, elapsed: float) -> void:
	var served: int = 0
	for order: Dictionary in _shift.orders.snapshots():
		if order.state == "served": served += 1
	model.advance(elapsed, served)
	if model.state == &"ringing" and not _rang:
		_rang = true
		_sound.stream = RING
		_sound.play()
	refresh()

func _answer() -> void:
	if not _shift.preparation._can_work(): return
	get_viewport().set_input_as_handled()
	if model.state == &"ringing": model.answer(_shift.session.shift_elapsed_seconds)
	else: _record = not _record
	refresh()

func refresh() -> void:
	var visible: bool = _shift.preparation._can_work()
	_button.visible = visible and _shift.shortcuts_visible
	_button.text = "Телефон · звонок" if model.state == &"ringing" else "Телефон · запись"
	_banner.visible = visible and (model.state == &"talking" or _record)
	_label.text = model.delivery_status


func _play_supplier() -> void:
	_sound.stream = PhoneService.RULES.supplier_audio
	_sound.play()


func _on_phase_changed(phase: ShiftSession.Phase) -> void:
	if phase == ShiftSession.Phase.REPORT:
		_sound.stop()
	refresh()

func _exit_tree() -> void:
	if is_instance_valid(_sound):
		_sound.stop()
		_sound.stream = null
