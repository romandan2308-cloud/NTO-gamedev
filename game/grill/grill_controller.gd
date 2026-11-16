class_name GrillController
extends Node

var _shift: ShiftController
var _panel: PanelContainer
var _bars: Array[ProgressBar] = []
var _choices: Array[OptionButton] = []
var _labels: Array[Label] = []
var _sound: AudioStreamPlayer

func configure(shift: ShiftController) -> void:
	_shift = shift
	_panel = PanelContainer.new()
	_panel.name = "GrillStatus"
	_panel.position = Vector2(900, 300)
	_panel.custom_minimum_size.x = 350
	_panel.add_theme_stylebox_override("panel", shift.get_node("Overlay/Margin").get_theme_stylebox("panel"))
	var box := VBoxContainer.new()
	_panel.add_child(box)
	shift.get_node("Overlay").add_child(_panel)
	for index: int in range(2):
		var label := Label.new()
		box.add_child(label)
		_labels.append(label)
		var choice := OptionButton.new()
		choice.allow_reselect = true
		choice.name = "Mode%d" % (index + 1)
		choice.add_item("Обычный")
		choice.add_item("Хрустящий")
		choice.item_selected.connect(_select.bind(index))
		box.add_child(choice)
		_choices.append(choice)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(310, 24)
		box.add_child(bar)
		_bars.append(bar)
	_sound = AudioStreamPlayer.new()
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	var data := PackedByteArray()
	data.resize(4410)
	for sample: int in range(data.size()):
		data[sample] = int(128 + 25 * sin(TAU * 660 * sample / 22050.0) * (1.0 - float(sample) / data.size()))
	wav.data = data
	_sound.stream = wav
	add_child(_sound)
	shift.fulfillment.grill_ready.connect(func(_id: StringName) -> void: _sound.play())
	shift.session.simulation_advanced.connect(func(_delta: float, _elapsed: float) -> void: refresh())
	shift.session.pause_changed.connect(func(_paused: bool) -> void: refresh())
	shift.get_node("World/CameraRig").view_changed.connect(func(_view: StringName) -> void: refresh())
	shift.receipt.modal_changed.connect(refresh)
	shift.fulfillment_panel.modal_changed.connect(refresh)
	refresh()

func _select(mode: int, index: int) -> void:
	if not _shift.session.clock.paused and _shift.session.phase != ShiftSession.Phase.REPORT:
		_shift.fulfillment.set_grill_mode(StringName("grill_%d" % (index + 1)), &"normal" if mode == 0 else &"crispy")
	refresh()


func _exit_tree() -> void:
	if is_instance_valid(_sound):
		_sound.stop()
		_sound.stream = null

func refresh() -> void:
	_panel.visible = _shift.get_node("World/CameraRig").current_view == &"grill" and not _shift.session.clock.paused and _shift.session.phase != ShiftSession.Phase.REPORT and not _shift.receipt.is_open() and not _shift.fulfillment_panel.is_open() and not (_shift.get_node("Overlay/HelpScreen") as Control).visible and _shift.fulfillment.held_order.is_empty()
	for index: int in range(2):
		var slot: StringName = StringName("grill_%d" % (index + 1))
		var dish: Dictionary = _shift.fulfillment.at_slot(slot)
		_choices[index].select(0 if _shift.fulfillment.grill_mode(slot) == &"normal" else 1)
		_choices[index].disabled = not dish.is_empty()
		_labels[index].text = "Гриль %d · %s" % [index + 1, "свободно" if dish.is_empty() else "№%s · поджарка %.0f%%" % [dish.order_id,minf(100.0,100.0*dish.heat/dish.heat_target)]]
		if not dish.is_empty() and dish.readiness == DishModel.Readiness.BURNT:
			_labels[index].text += " · ПОДГОРЕЛО"
		elif not dish.is_empty() and dish.readiness == DishModel.Readiness.COOKED:
			_labels[index].text += " · ГОТОВО"
		_bars[index].value = 0.0 if dish.is_empty() else minf(100.0, 100.0 * dish.heat / dish.heat_target)
