class_name PhoneController
extends Node
var model := PhoneService.new()
var _shift: ShiftController
var _button: Button
var _banner: PanelContainer
var _label: Label
var _record: bool = false
var _sound: AudioStreamPlayer
var _rang: bool = false
var _spoke: bool = false
var _voice: AudioStreamPlayer

func configure(shift: ShiftController) -> void:
	_shift = shift
	_button = Button.new()
	_button.name = "PhoneButton"
	_button.position = Vector2(24, 350)
	_button.size = Vector2(235, 44)
	shift.get_node("Overlay").add_child(_button)
	_button.pressed.connect(_answer)
	_banner = PanelContainer.new()
	_banner.name = "PhoneSubtitles"
	_banner.custom_minimum_size = Vector2(590, 80)
	_banner.add_theme_stylebox_override("panel", shift.get_node("Overlay/Margin").get_theme_stylebox("panel"))
	_label = Label.new()
	_label.custom_minimum_size.x = 558
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 19)
	_banner.add_child(_label)
	shift.get_node("Overlay").add_child(_banner)
	_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_banner.offset_left = -350.0
	_banner.offset_right = 240.0
	_banner.offset_top = -210.0
	_banner.offset_bottom = -130.0
	_sound = AudioStreamPlayer.new()
	_sound.stream = preload("res://assets/audio/phone.wav")
	_sound.volume_db = -5.0
	add_child(_sound)
	_voice = AudioStreamPlayer.new()
	_voice.stream = preload("res://assets/audio/supplier.wav")
	_voice.volume_db = -3.0
	add_child(_voice)
	shift.session.simulation_advanced.connect(_advance)
	shift.session.phase_changed.connect(func(_phase: ShiftSession.Phase) -> void: refresh())
	shift.session.pause_changed.connect(func(_paused: bool) -> void: refresh())
	shift.receipt.modal_changed.connect(refresh)
	shift.fulfillment_panel.modal_changed.connect(refresh)
	shift.menu_panel.modal_changed.connect(refresh)
	shift.get_node("Overlay/HelpScreen").visibility_changed.connect(refresh)
	shift.interaction.world_pressed.connect(func(target: KitchenFocusArea, _position: Vector3) -> void:
		if target.station_id == &"phone": _answer())
	refresh()

func _advance(_delta: float, elapsed: float) -> void:
	var served: int = 0
	for order: Dictionary in _shift.orders.snapshots():
		if order.state == "served": served += 1
	model.advance(elapsed, served, _shift.session.phase != ShiftSession.Phase.TUTORIAL)
	if model.state == &"ringing" and not _rang:
		_rang = true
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
	_button.visible = visible
	_button.text = "Телефон · звонок" if model.state == &"ringing" else "Телефон · запись"
	_banner.visible = not _shift.tutorial_mode and visible and (model.state == &"talking" or _record)
	if model.state == &"talking" and not _spoke:
		_spoke = true
		_voice.play()
	_label.text = PhoneService.RULES.supplier_line if model.state in [&"talking", &"complete"] else model.delivery_status

func _exit_tree() -> void:
	if is_instance_valid(_voice):
		_voice.stop()
		_voice.stream = null
	if is_instance_valid(_sound):
		_sound.stop()
		_sound.stream = null
