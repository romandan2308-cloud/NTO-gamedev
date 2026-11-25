class_name GuestQueueView
extends Node3D

const REACTION_SECONDS: float = 0.72
const WALK_SPEED: float = 1.16
const DOOR_SECONDS: float = 0.36
const INTO_LANE: float = 0.40
enum ExitStage { REACTION, BACK_LANE, DOORWAY, OPENING, OUTSIDE, CLOSING }
var _door: GuestDoor
var _exit_order: StringName
var _door_motion: float = 0.0
var _approaching: Node3D
var _approach: Dictionary = {}
var _shift: ShiftController
var _guests: Dictionary[StringName, Node3D] = {}
var _departing: Dictionary[StringName, Dictionary] = {}
var _animation_time: float = 0.0

func configure(shift: ShiftController) -> void:
	_shift = shift
	_door = shift.get_node("World/Kitchen/Room/GuestDoor")
	refresh()

func refresh() -> void:
	if _shift.queue == null: return
	var active: Array[Dictionary] = _shift.queue.active()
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
				guest = _make_numbered_guest(order.guest_type)
				guest.position = _queue_spot(index)
			_guests[order.id] = guest
		var guest: Node3D = _guests[order.id]
		guest.set_meta(&"target_x", _queue_spot(index).x)
		var label: Label3D = guest.get_node("Number")
		label.text = "№%s" % order.id
		label.show()
	for id: StringName in _guests.keys():
		if id not in ids:
			var order: Dictionary = _shift.orders.snapshot(id)
			var reaction: StringName = &"cancelled" if order.state == "cancelled" else &"happy" if order.get("rating",0.0) >= 70.0 else &"unhappy"
			var guest: Node3D = _guests[id]
			(guest.get_node("Number") as Label3D).text = "Отмена" if reaction == &"cancelled" else "Спасибо!" if reaction == &"happy" else "Эх…"
			_departing[id] = {"node": guest, "time": 0.0, "reaction": reaction, "stage": ExitStage.REACTION}
			if order.state == "served":
				_add_takeaway(guest)
			_guests.erase(id)
	_sync_approach(_shift.queue.approaching())


func _make_numbered_guest(profile: StringName) -> Node3D:
	var guest: Node3D = ArtShapes.guest(QueueService.GUESTS.profiles[profile].color, profile)
	guest.set_meta(&"profile", profile)
	var label := Label3D.new()
	label.name = "Number"
	label.position = Vector3(0, 2.03, 0.13)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	label.font_size = 38
	label.hide()
	guest.add_child(label)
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
	return Vector3(-2.4 + slot * 1.2, 0, _door.position.z + GuestDoor.INDOOR_DISTANCE)


func _sync_approach(walk: Dictionary) -> void:
	if _approaching != null and (walk.is_empty() or _approach.started_at != walk.started_at):
		_approaching.queue_free()
		_approaching = null
	_approach = walk
	if walk.is_empty():
		if _exit_order.is_empty():
			_door.set_open(0.0)
		return
	if _approaching == null:
		_approaching = _make_numbered_guest(walk.guest_type)
	var inside: Vector3 = _door.position + Vector3.BACK * GuestDoor.INDOOR_DISTANCE
	var outside: Vector3 = _door.position + Vector3.FORWARD * GuestDoor.OUTDOOR_DISTANCE
	var progress: float = walk.progress
	if progress < INTO_LANE:
		var step: float = clampf(inverse_lerp(0.07, INTO_LANE, progress), 0.0, 1.0)
		_approaching.position = outside.lerp(inside, step)
		_approaching.rotation.y = lerpf(0.0, -PI / 2.0, smoothstep(0.82, 1.0, step))
	else:
		_approaching.position = inside.lerp(_queue_spot(walk.slot), inverse_lerp(INTO_LANE, 1.0, progress))
		_approaching.rotation.y = -PI / 2.0
	_door.set_open(minf(inverse_lerp(0.0, 0.07, progress), inverse_lerp(0.42, 0.31, progress)))
	_walk_pose(_approaching, maxf(progress - 0.07, 0.0) * _shift.queue.rules.approach_seconds * 9.2)


func _walk_pose(guest: Node3D, phase: float) -> void:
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
			guest.position.x = move_toward(guest.position.x, target, delta * 0.95)
		guest.rotation.y = lerp_angle(guest.rotation.y, -PI / 2.0 if walking else 0.0, minf(1.0, delta * 7.0))
		if walking:
			_walk_pose(guest, _animation_time * 9.2)
		else:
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


func _advance_exit(delta: float) -> void:
	if _exit_order.is_empty():
		_exit_order = _departing.keys()[0]
	var state: Dictionary = _departing[_exit_order]
	var guest: Node3D = state.node
	var lane: float = _door.position.z + GuestDoor.EXIT_LANE_DISTANCE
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
			if _walk_to(guest, Vector3(_door.position.x, 0, lane), delta):
				state.stage = ExitStage.OPENING
				_door_motion = 0.0
		ExitStage.OPENING:
			_door_motion = minf(1.0, _door_motion + delta / DOOR_SECONDS)
			_door.set_open(_door_motion)
			if _door_motion >= 1.0:
				state.stage = ExitStage.OUTSIDE
		ExitStage.OUTSIDE:
			if _walk_to(guest, _door.position + Vector3.FORWARD * GuestDoor.OUTDOOR_DISTANCE, delta):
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
	if guest.position.is_equal_approx(target):
		guest.get_node("Leg1").rotation.x = 0.0
		guest.get_node("Leg-1").rotation.x = 0.0
		return true
	_walk_pose(guest, _animation_time * 9.2)
	return false


func _add_takeaway(guest: Node3D) -> void:
	var arm: Node3D = guest.get_node("Arm1")
	var wrap := ArtShapes.cylinder(arm, "Takeaway", 0.049, 0.19, Vector3(0.01, -0.49, 0.08),
		ArtShapes.material(Color("#dfab66")), 8)
	wrap.rotation.z = PI / 3.0
