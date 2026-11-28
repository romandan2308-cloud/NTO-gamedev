class_name GuestQueueView
extends Node3D

const REACTION_SECONDS: float = 0.72
const THANKS_SECONDS: float = 1.4
const THANKS_RISE: float = 0.18
const THANKS_MAX_WIDTH: float = 0.90
const THANKS_HUD_GAP: float = 8.0
const THANKS_BY_LOOK: Dictionary[int, String] = {
	GuestModel.Look.COURIER: "Спасибо, я побежал!",
	GuestModel.Look.NEIGHBOUR: "Спасибо внучек",
	GuestModel.Look.CRISPY: "От души брат",
	GuestModel.Look.HOODIE: "Благодарю",
	GuestModel.Look.COMMUTER: "Спасибо",
	GuestModel.Look.BEANIE: "Ай спасибо друг",
	GuestModel.Look.WORKER: "Спасибо мужик",
}
const DISAPPOINTED_BY_LOOK: Dictionary[int, Dictionary] = {
	GuestModel.Look.COURIER: {
		&"": "Ладно, всё равно не мне есть",
		&"waiting": "Эх, я уже опаздываю.",
	},
	GuestModel.Look.NEIGHBOUR: {
		&"": "Внучек, в этот раз не очень.",
		&"composition": "Внучек, я другое просила.",
	},
	GuestModel.Look.CRISPY: {
		&"": "Брат, в этот раз мимо.",
		&"heat": "Брат, с корочкой не вышло.",
		&"cooling": "Брат, она уже остыла.",
	},
}
const WALK_SPEED: float = 1.16
const DOOR_SECONDS: float = 0.36
const INTO_LANE: float = 0.40
const STEP_LENGTH: float = 0.39
const PATIENCE_SHADER: Shader = preload("res://assets/materials/guest_patience.gdshader")
const STEP_SAMPLES: Array[AudioStream] = [
	preload("res://assets/audio/guest-step-1.wav"),
	preload("res://assets/audio/guest-step-2.wav"),
	preload("res://assets/audio/guest-step-3.wav"),
]
const ORDER_MURMUR: AudioStream = preload("res://assets/audio/guest-order-murmur.mp3")
const ORDER_VOICE_SPEEDS: Array[float] = [0.96, 1.06, 0.91, 1.10, 0.94, 1.04, 0.98]
enum ExitStage { REACTION, BACK_LANE, DOORWAY, TURN, OPENING, OUTSIDE, CLOSING }
var _door: GuestDoor
var _queue_start: Marker3D
var _exit_order: StringName
var _door_motion: float = 0.0
var _approaching: Node3D
var _approach: Dictionary = {}
var _shift: ShiftController
var _guests: Dictionary[StringName, Node3D] = {}
var _departing: Dictionary[StringName, Dictionary] = {}
var _animation_time: float = 0.0
var _footsteps := AudioStreamRandomizer.new()

func configure(shift: ShiftController) -> void:
	_shift = shift
	_door = shift.get_node("World/Kitchen/Room/GuestDoor")
	_queue_start = shift.get_node("World/Kitchen/Room/GuestQueueStart")
	_footsteps.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	_footsteps.random_pitch = 1.06
	for sample: AudioStream in STEP_SAMPLES:
		_footsteps.add_stream(-1, sample)
	shift.session.phase_changed.connect(_on_phase_changed)
	refresh()

func refresh() -> void:
	var active: Array[Dictionary] = _shift.orders.snapshots().filter(func(order: Dictionary) -> bool: return order.state == "active")
	var ids: Array[StringName] = []
	for index: int in range(active.size()):
		var order: Dictionary = active[index]
		ids.append(order.id)
		if not _guests.has(order.id):
			var guest: Node3D
			if _approaching != null and is_equal_approx(order.arrived_at, float(_approach.reaches_at)) and order.guest_type == _approach.guest_type:
				guest = _approaching
				guest.position = _queue_spot(_approach.slot)
				_approaching = null
				_approach.clear()
			else:
				guest = _make_numbered_guest(order.guest_type, int(order.id) - 1)
				guest.position = _queue_spot(index)
			_guests[order.id] = guest
			_play_order_voice(guest, order)
		var guest: Node3D = _guests[order.id]
		guest.set_meta(&"target_x", _queue_spot(index).x)
		var label: Label3D = guest.get_node("Number")
		label.text = "№%s" % order.id
		label.show()
		var patience: MeshInstance3D = guest.get_node("Patience")
		var material: ShaderMaterial = patience.material_override
		var waited: float = _shift.session.shift_elapsed_seconds - order.arrived_at
		material.set_shader_parameter(&"remaining", 1.0 - SatisfactionModel.waiting_fraction(waited, order.patience_seconds))
		patience.show()
	var success_threshold: float = SatisfactionModel.DEFAULT_RULES.success_threshold.value
	for id: StringName in _guests.keys():
		if id not in ids:
			var order: Dictionary = _shift.orders.snapshot(id)
			var reaction: StringName = &"cancelled" if order.state == "cancelled" else &"happy" if order.get("rating", 0.0) >= success_threshold else &"unhappy"
			var guest: Node3D = _guests[id]
			_stop_order_voice(guest)
			guest.get_node("Number").hide()
			guest.get_node("Patience").hide()
			var departure: Dictionary = {"node": guest, "time": 0.0, "reaction": reaction, "stage": ExitStage.REACTION}
			if order.state == "served":
				_add_takeaway(guest)
				var look: int = guest.get_meta(&"look")
				_add_thanks(guest, _farewell_line(look, id, reaction), departure)
			_departing[id] = departure
			_guests.erase(id)
	_sync_approach(_shift.queue.approaching() if _shift.queue != null else {})


func _play_order_voice(guest: Node3D, order: Dictionary) -> void:
	if _shift.queue == null:
		return
	var index: int = posmod(int(order.id) - 1, ORDER_VOICE_SPEEDS.size())
	var speed: float = ORDER_VOICE_SPEEDS[index]
	var offset: float = maxf(0.0, _shift.session.shift_elapsed_seconds - order.arrived_at) * speed
	if offset >= ORDER_MURMUR.get_length():
		return
	var voice := AudioStreamPlayer3D.new()
	voice.name = "OrderVoice"
	voice.position = Vector3(0.0, 1.72, 0.14)
	voice.stream = ORDER_MURMUR
	voice.pitch_scale = speed
	voice.unit_size = 5.5
	voice.max_distance = 12.0
	voice.volume_db = -9.0
	guest.add_child(voice)
	voice.play(offset)


func _stop_order_voice(guest: Node3D) -> void:
	var voice := guest.get_node_or_null("OrderVoice") as AudioStreamPlayer3D
	if voice != null:
		voice.stop()


func _on_phase_changed(phase: ShiftSession.Phase) -> void:
	if phase in [ShiftSession.Phase.MENU, ShiftSession.Phase.REPORT]:
		for guest: Node3D in _guests.values():
			_stop_order_voice(guest)


func _make_numbered_guest(profile: StringName, sequence: int) -> Node3D:
	var guest: Node3D = GuestModel.create(profile, sequence)
	guest.set_meta(&"profile", profile)
	var label := Label3D.new()
	label.font = ThemeDB.fallback_font
	label.name = "Number"
	label.position = Vector3(0, 2.03, 0.13)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	label.font_size = 38
	label.hide()
	guest.add_child(label)
	var bar := MeshInstance3D.new()
	bar.name = "Patience"
	bar.position = Vector3(0, 2.17, 0.13)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plate := QuadMesh.new()
	plate.size = Vector2(0.48, 0.069)
	bar.mesh = plate
	var material := ShaderMaterial.new()
	material.shader = PATIENCE_SHADER
	bar.material_override = material
	bar.hide()
	guest.add_child(bar)
	var footsteps := AudioStreamPlayer3D.new()
	footsteps.name = "Footsteps"
	footsteps.position.y = 0.04
	footsteps.stream = _footsteps
	footsteps.unit_size = 6.0
	footsteps.max_distance = 14.0
	footsteps.volume_db = -9.0
	guest.add_child(footsteps)
	add_child(guest)
	return guest


func blocks_admission() -> bool:
	if not _departing.is_empty():
		return true
	for id: StringName in _guests:
		if _shift.orders.snapshot(id).state != "active":
			return true
	return false


func _queue_spot(slot: int) -> Vector3:
	var offset: int = slot if slot < 2 else 1 - slot
	return to_local(_queue_start.global_position) + Vector3.RIGHT * (offset * 1.2)


func _sync_approach(walk: Dictionary) -> void:
	if _approaching != null and (walk.is_empty() or _approach.started_at != walk.started_at):
		_approaching.queue_free()
		_approaching = null
	_approach = walk
	if walk.is_empty():
		if _exit_order.is_empty():
			_door.set_open(0.0)
		return
	var inside: Vector3 = _door.inside()
	var outside: Vector3 = _door.outside()
	if _approaching == null:
		_approaching = _make_numbered_guest(walk.guest_type, walk.appearance_index)
		_approaching.position = outside
	var previous: Vector3 = _approaching.position
	var progress: float = walk.progress
	if progress < INTO_LANE:
		var step: float = clampf(inverse_lerp(0.07, INTO_LANE, progress), 0.0, 1.0)
		_approaching.position = outside.lerp(inside, step) + Vector3.UP * previous.y
	else:
		_approaching.position = inside.lerp(_queue_spot(walk.slot), inverse_lerp(INTO_LANE, 1.0, progress)) + Vector3.UP * previous.y
	_approaching.rotation.y = -PI / 2.0
	_door.set_open(minf(inverse_lerp(0.0, 0.07, progress), inverse_lerp(0.42, 0.31, progress)))
	_animate_walk(_approaching, previous)


func _animate_walk(guest: Node3D, previous: Vector3) -> void:
	var distance := Vector2(guest.position.x - previous.x, guest.position.z - previous.z).length()
	if is_zero_approx(distance):
		return
	var old_phase: float = guest.get_meta(&"walk_phase", 0.0)
	var phase: float = old_phase + distance * PI / STEP_LENGTH
	var step: int = floori(phase / PI)
	if step != floori(old_phase / PI):
		var sound: AudioStreamPlayer3D = guest.get_node("Footsteps")
		sound.position.x = 0.14 if step % 2 == 0 else -0.14
		sound.play()
	guest.set_meta(&"walk_phase", phase)
	var stride: float = sin(phase)
	guest.position.y = absf(stride) * 0.045
	guest.get_node("Leg1").rotation.x = stride * 0.38
	guest.get_node("Leg-1").rotation.x = -stride * 0.38
	guest.get_node("Arm1").rotation.x = -stride * 0.3
	guest.get_node("Arm-1").rotation.x = stride * 0.3


func _process(delta: float) -> void:
	_animation_time += delta
	var index: int = 0
	for guest: Node3D in _guests.values():
		var phase: float = _animation_time * 1.8 + index
		var target: float = guest.get_meta(&"target_x")
		# Departing guests first vacate the queue line so a waiting guest cannot walk through them.
		var walking: bool = _departing.is_empty() and not is_equal_approx(guest.position.x, target)
		if walking:
			var previous: Vector3 = guest.position
			guest.position.x = move_toward(guest.position.x, target, delta * 0.95)
			_animate_walk(guest, previous)
		guest.rotation.y = lerp_angle(guest.rotation.y, -PI / 2.0 if walking else 0.0, minf(1.0, delta * 7.0))
		if not walking:
			guest.position.y = sin(phase) * 0.008
			guest.get_node("Leg1").rotation.x = 0.0
			guest.get_node("Leg-1").rotation.x = 0.0
			guest.get_node("Arm1").rotation.x = sin(phase) * 0.04
			guest.get_node("Arm-1").rotation.x = 0.0
		guest.get_node("Head").rotation.z = sin(phase * 0.4) * 0.025
		index += 1
	for state: Dictionary in _departing.values():
		state.time += delta
		var guest: Node3D = state.node
		if state.stage == ExitStage.REACTION:
			guest.get_node("Arm1").rotation.z = -0.85 + sin(state.time * 12.0) * 0.16 if state.reaction == &"happy" else 0.12
	if _approaching == null and not _departing.is_empty():
		_advance_exit(delta)
	for state: Dictionary in _departing.values():
		var thanks: Label3D = state.get("thanks")
		if thanks != null:
			var progress: float = state.time / THANKS_SECONDS
			if progress >= 1.0:
				thanks.hide()
				thanks.queue_free()
				state.erase("thanks")
				state.erase("thanks_size")
			else:
				_position_thanks(thanks, state.thanks_size, progress)
				var alpha: float = 1.0 - smoothstep(0.58, 1.0, progress)
				thanks.modulate.a = alpha
				thanks.outline_modulate.a = alpha


func _advance_exit(delta: float) -> void:
	if _exit_order.is_empty():
		_exit_order = _departing.keys()[0]
	var state: Dictionary = _departing[_exit_order]
	var guest: Node3D = state.node
	var inside: Vector3 = _door.inside()
	var lane: float = inside.z - GuestDoor.EXIT_LANE_OFFSET
	match int(state.stage):
		ExitStage.REACTION:
			if state.time >= REACTION_SECONDS:
				guest.get_node("Number").hide()
				guest.get_node("Arm1").rotation.z = 0.0
				state.stage = ExitStage.BACK_LANE
		ExitStage.BACK_LANE:
			if _walk_to(guest, Vector3(guest.position.x, 0, lane), delta):
				state.stage = ExitStage.DOORWAY
		ExitStage.DOORWAY:
			if _walk_to(guest, Vector3(inside.x, 0, lane), delta):
				state.stage = ExitStage.TURN
		ExitStage.TURN:
			if _walk_to(guest, inside, delta):
				state.stage = ExitStage.OPENING
				_door_motion = 0.0
		ExitStage.OPENING:
			_door_motion = minf(1.0, _door_motion + delta / DOOR_SECONDS)
			_door.set_open(_door_motion)
			if _door_motion >= 1.0:
				state.stage = ExitStage.OUTSIDE
		ExitStage.OUTSIDE:
			if _walk_to(guest, _door.outside(), delta):
				state.stage = ExitStage.CLOSING
				guest.hide()
		ExitStage.CLOSING:
			_door_motion = maxf(0.0, _door_motion - delta / DOOR_SECONDS)
			_door.set_open(_door_motion)
			if _door_motion <= 0.0:
				guest.queue_free()
				_departing.erase(_exit_order)
				_exit_order = &""


func _walk_to(guest: Node3D, target: Vector3, delta: float) -> bool:
	var flat: Vector3 = guest.position * Vector3(1, 0, 1)
	var direction: Vector3 = target - flat
	guest.rotation.y = lerp_angle(guest.rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 9.0))
	guest.position = flat.move_toward(target, WALK_SPEED * delta)
	var arrived: bool = guest.position.is_equal_approx(target)
	_animate_walk(guest, flat)
	if arrived:
		guest.position.y = target.y
		guest.get_node("Leg1").rotation.x = 0.0
		guest.get_node("Leg-1").rotation.x = 0.0
	return arrived


func _add_takeaway(guest: Node3D) -> void:
	var arm: Node3D = guest.get_node("Arm1")
	var wrap := ArtShapes.cylinder(arm, "Takeaway", 0.049, 0.19, Vector3(0.01, -0.49, 0.08),
		ArtShapes.material(Color("#dfab66")), 8)
	wrap.rotation.z = PI / 3.0


func _farewell_line(look: int, order_id: StringName, reaction: StringName) -> String:
	if reaction != &"unhappy" or not DISAPPOINTED_BY_LOOK.has(look):
		return THANKS_BY_LOOK.get(look, "спасибо!")
	var lines: Dictionary = DISAPPOINTED_BY_LOOK[look]
	var result: Dictionary = _shift.fulfillment.result(order_id)
	var strongest_penalty: float = 0.0
	var cause: StringName = &""
	for reason: Dictionary in result.get("reasons", []):
		var penalty: float = reason.penalty
		if penalty > strongest_penalty:
			strongest_penalty = penalty
			cause = reason.category
	if cause == &"patience":
		cause = &"waiting"
	return lines.get(cause, lines[&""])


func _add_thanks(guest: Node3D, line: String, departure: Dictionary) -> void:
	var order_number: Label3D = guest.get_node("Number")
	var thanks := Label3D.new()
	thanks.name = "Thanks"
	thanks.text = line
	thanks.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	thanks.font = order_number.font
	thanks.font_size = 32
	var text_size: Vector2 = thanks.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, thanks.font_size)
	thanks.pixel_size = minf(0.00325, THANKS_MAX_WIDTH / maxf(1.0, text_size.x))
	thanks.modulate = Color("#fff0d3")
	thanks.outline_modulate = Color("#151b20")
	thanks.outline_size = 6
	guest.add_child(thanks)
	departure["thanks"] = thanks
	departure["thanks_size"] = (text_size + Vector2.ONE * thanks.outline_size * 2.0) * thanks.pixel_size
	_position_thanks(thanks, departure.thanks_size, 0.0)


func _position_thanks(thanks: Label3D, size: Vector2, progress: float) -> void:
	var guest: Node3D = thanks.get_parent()
	var number: Label3D = guest.get_node("Number")
	var rise: Vector3 = Vector3.UP * THANKS_RISE
	thanks.position = number.position + rise * progress
	var camera: Camera3D = get_viewport().get_camera_3d()
	var pause_panel: Control = _shift._menu_bar
	if camera == null or not pause_panel.is_visible_in_tree() or camera.is_position_behind(thanks.global_position):
		return

	var center: Vector2 = camera.unproject_position(thanks.global_position)
	var right: Vector3 = camera.global_basis.x.normalized()
	var pixels_per_unit: float = camera.unproject_position(thanks.global_position + right).x - center.x
	var label_scale: Vector3 = thanks.global_basis.get_scale().abs()
	var half_size: Vector2 = size * Vector2(label_scale.x, label_scale.y) * pixels_per_unit * 0.5
	# Учитываем весь подъём реплики, чтобы она не прыгала вбок посреди анимации.
	var start: Vector2 = camera.unproject_position(number.global_position)
	var finish: Vector2 = camera.unproject_position(guest.to_global(number.position + rise))
	var travel_bounds := Rect2(start.min(finish) - half_size, (start - finish).abs() + half_size * 2.0)
	var protected_area: Rect2 = pause_panel.get_global_rect().grow(THANKS_HUD_GAP)
	if travel_bounds.intersects(protected_area):
		var shift_right: float = maxf(0.0, protected_area.end.x - (center.x - half_size.x))
		thanks.global_position += right * (shift_right / pixels_per_unit)
