class_name GrillController
extends Node

const HEATING_COLOR := Color(0.73, 0.87, 0.53)
const READY_DARK := Color(0.64, 0.11, 0.13)
const READY_BRIGHT := Color(1.0, 0.40, 0.30)

var _shift: ShiftController
var _panel: PanelContainer
var _indicators: HBoxContainer
var _indicator_bars: Array[ProgressBar] = []
var _indicator_labels: Array[Label] = []
var _fills: Array[StyleBoxFlat] = []
var _bars: Array[ProgressBar] = []
var _choices: Array[OptionButton] = []
var _labels: Array[Label] = []
var _steam: Array[CPUParticles3D] = []
var _sound: AudioStreamPlayer
var _sizzle: AudioStreamPlayer
var _grill_art: GrillArt

func configure(shift: ShiftController) -> void:
	_shift = shift
	_panel = PanelContainer.new()
	_panel.name = "GrillStatus"
	_panel.custom_minimum_size.x = 350
	_panel.add_theme_stylebox_override("panel", shift.get_node("Overlay/Margin").get_theme_stylebox("panel"))
	var box := VBoxContainer.new()
	_panel.add_child(box)
	shift.get_node("Overlay").add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -380.0
	_panel.offset_right = -30.0
	_panel.offset_top = 300.0
	_indicators = HBoxContainer.new()
	_indicators.name = "GrillIndicators"
	_indicators.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicators.add_theme_constant_override("separation", 12)
	shift.get_node("Overlay").add_child(_indicators)
	_indicators.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_indicators.offset_left = -378.0
	_indicators.offset_right = -50.0
	_indicators.offset_top = 74.0
	var indicator_style := StyleBoxFlat.new()
	indicator_style.bg_color = Color(0.07, 0.10, 0.13, 0.96)
	indicator_style.set_corner_radius_all(4)
	indicator_style.set_content_margin_all(3.0)
	indicator_style.content_margin_left = 7.0
	for index: int in range(2):
		var label := Label.new()
		label.custom_minimum_size.x = 318
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
		var fill := StyleBoxFlat.new()
		fill.bg_color = HEATING_COLOR
		fill.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("fill", fill)
		_fills.append(fill)
		box.add_child(bar)
		_bars.append(bar)
		var compact := VBoxContainer.new()
		compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
		compact.add_theme_constant_override("separation", 2)
		_indicators.add_child(compact)
		var caption := Label.new()
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_font_size_override("font_size", 15)
		caption.add_theme_stylebox_override("normal", indicator_style)
		compact.add_child(caption)
		_indicator_labels.append(caption)
		var status := ProgressBar.new()
		status.name = "Grill%d" % (index + 1)
		status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status.custom_minimum_size = Vector2(158, 8)
		status.show_percentage = false
		status.add_theme_stylebox_override("fill", fill)
		compact.add_child(status)
		_indicator_bars.append(status)
		var steam := CPUParticles3D.new()
		steam.name = "Steam%d" % (index+1)
		steam.emitting = false
		steam.amount = 10
		steam.lifetime = 1.2
		steam.preprocess = 0.7
		steam.direction = Vector3.UP
		steam.gravity = Vector3.ZERO
		steam.initial_velocity_min = 0.12
		steam.initial_velocity_max = 0.20
		steam.scale_amount_min = 0.4
		steam.scale_amount_max = 1.0
		steam.color = Color(0.8,0.85,0.9,0.16)
		steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		steam.emission_box_extents = Vector3(0.2,0.01,0.15)
		var puff := QuadMesh.new()
		puff.size = Vector2(0.10,0.14)
		var steam_material := StandardMaterial3D.new()
		steam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		steam_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		steam_material.vertex_color_use_as_albedo = true
		puff.material = steam_material
		steam.mesh = puff
		steam.position = shift.get_node("World/Kitchen/Stations/Grill%d" % (index+1)).global_position + Vector3.UP*0.2
		shift.get_node("World").add_child(steam)
		_steam.append(steam)
	_grill_art = shift.get_node("World/Kitchen/GrillBase/Details")
	_sizzle = AudioStreamPlayer.new()
	var roasting: AudioStreamMP3 = preload("res://assets/audio/grill-sizzle.mp3").duplicate()
	roasting.loop = true
	_sizzle.stream = roasting
	_sizzle.volume_db = -19.0
	add_child(_sizzle)
	_sound = AudioStreamPlayer.new()
	_sound.stream = preload("res://assets/audio/grill.wav")
	_sound.volume_db = -5.0
	add_child(_sound)
	shift.fulfillment.grill_ready.connect(func(_id: StringName) -> void: _sound.play())
	shift.session.simulation_advanced.connect(func(_delta: float, _elapsed: float) -> void: refresh())
	shift.session.pause_changed.connect(func(_paused: bool) -> void: refresh())
	shift.get_node("World/Kitchen/CameraRig").view_changed.connect(func(_view: StringName) -> void: refresh())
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
	if is_instance_valid(_sizzle):
		_sizzle.stop()
		_sizzle.stream = null

func refresh() -> void:
	var kitchen_visible: bool = not _shift.session.clock.paused and _shift.session.phase != ShiftSession.Phase.REPORT \
		and not _shift.receipt.is_open() and not _shift.fulfillment_panel.is_open() \
		and not (_shift.get_node("Overlay/HelpScreen") as Control).visible
	_indicators.visible = kitchen_visible
	_panel.visible = kitchen_visible and _shift._camera_rig.current_view == &"grill" and _shift.fulfillment.held_order.is_empty()
	var sizzling: bool = false
	for index: int in range(2):
		var slot: StringName = StringName("grill_%d" % (index + 1))
		var dish: Dictionary = _shift.fulfillment.at_slot(slot)
		var on_grill: bool = not dish.is_empty() and _shift.session.phase != ShiftSession.Phase.REPORT
		sizzling = sizzling or on_grill
		_grill_art.update_channel(index, _shift.fulfillment.grill_mode(slot) == &"crispy", on_grill)
		_steam[index].emitting = on_grill
		_choices[index].select(0 if _shift.fulfillment.grill_mode(slot) == &"normal" else 1)
		_choices[index].disabled = not dish.is_empty()
		_labels[index].text = "Гриль %d · %s" % [index + 1, "свободно" if dish.is_empty() else "№%s · поджарка %.0f%%" % [dish.order_id,minf(100.0,100.0*dish.heat/dish.heat_target)]]
		_indicator_labels[index].text = "Гриль %d" % (index + 1)
		var color: Color = HEATING_COLOR
		if not dish.is_empty() and dish.readiness == DishModel.Readiness.BURNT:
			_labels[index].text += " · ПОДГОРЕЛО"
			_indicator_labels[index].text += " · подгорело"
			color = READY_DARK
		elif not dish.is_empty() and dish.readiness == DishModel.Readiness.COOKED:
			_labels[index].text += " · ГОТОВО"
			_indicator_labels[index].text += " · готово"
			var pulse: float = (1.0 + sin(TAU * _shift.session.clock.elapsed_seconds)) * 0.5
			color = READY_DARK.lerp(READY_BRIGHT, pulse)
		_fills[index].bg_color = color
		_bars[index].value = 0.0 if dish.is_empty() else minf(100.0, 100.0 * dish.heat / dish.heat_target)
		_indicator_bars[index].value = _bars[index].value
	if sizzling and not _sizzle.playing:
		_sizzle.play()
	elif not sizzling and _sizzle.playing:
		_sizzle.stop()
	_sizzle.stream_paused = _shift.session.clock.paused
