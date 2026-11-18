class_name GrillController
extends Node

var _shift: ShiftController
var _panel: PanelContainer
var _bars: Array[ProgressBar] = []
var _choices: Array[OptionButton] = []
var _labels: Array[Label] = []
var _steam: Array[CPUParticles3D] = []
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
		box.add_child(bar)
		_bars.append(bar)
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

func refresh() -> void:
	_panel.visible = _shift.get_node("World/Kitchen/CameraRig").current_view == &"grill" and not _shift.session.clock.paused and _shift.session.phase != ShiftSession.Phase.REPORT and not _shift.receipt.is_open() and not _shift.fulfillment_panel.is_open() and not (_shift.get_node("Overlay/HelpScreen") as Control).visible and _shift.fulfillment.held_order.is_empty()
	for index: int in range(2):
		var slot: StringName = StringName("grill_%d" % (index + 1))
		var dish: Dictionary = _shift.fulfillment.at_slot(slot)
		_steam[index].emitting = not dish.is_empty()
		_choices[index].select(0 if _shift.fulfillment.grill_mode(slot) == &"normal" else 1)
		_choices[index].disabled = not dish.is_empty()
		_labels[index].text = "Гриль %d · %s" % [index + 1, "свободно" if dish.is_empty() else "№%s · поджарка %.0f%%" % [dish.order_id,minf(100.0,100.0*dish.heat/dish.heat_target)]]
		if not dish.is_empty() and dish.readiness == DishModel.Readiness.BURNT:
			_labels[index].text += " · ПОДГОРЕЛО"
		elif not dish.is_empty() and dish.readiness == DishModel.Readiness.COOKED:
			_labels[index].text += " · ГОТОВО"
		_bars[index].value = 0.0 if dish.is_empty() else minf(100.0, 100.0 * dish.heat / dish.heat_target)
