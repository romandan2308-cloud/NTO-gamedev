class_name GuestQueueView
extends Node3D

const WALK_START := Vector3(3.72, 0.0, -2.8)
var _approaching: Node3D
var _approach: Dictionary = {}
var _shift: ShiftController
var _guests: Dictionary[StringName, Node3D] = {}
var _departing: Dictionary[StringName, Dictionary] = {}
var _animation_time: float = 0.0

func configure(shift: ShiftController) -> void:
	_shift = shift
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
			_departing[id] = {"node": guest, "time": 0.0, "reaction": reaction}
			_guests.erase(id)
	_sync_approach(_shift.queue.approaching())


func _make_numbered_guest(profile: StringName) -> Node3D:
	var guest: Node3D = _make_guest(profile)
	guest.set_meta(&"profile", profile)
	var label := Label3D.new()
	label.name = "Number"
	label.position = Vector3(0, 2.05, 0.8)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	label.font_size = 38
	label.hide()
	guest.add_child(label)
	add_child(guest)
	return guest


func _queue_spot(slot: int) -> Vector3:
	return Vector3(-2.4 + slot * 1.2, 0, -2.8)


func _sync_approach(walk: Dictionary) -> void:
	if _approaching != null and (walk.is_empty() or _approach.started_at != walk.started_at):
		_approaching.queue_free()
		_approaching = null
	_approach = walk
	if walk.is_empty():
		return
	if _approaching == null:
		_approaching = _make_numbered_guest(walk.guest_type)
	_approaching.position = WALK_START.lerp(_queue_spot(walk.slot), walk.progress)
	_approaching.rotation.y = -PI / 2.0
	_walk_pose(_approaching, walk.progress * _shift.queue.rules.approach_seconds * 9.2)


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
		var walking: bool = not is_equal_approx(guest.position.x, target)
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
	for id: StringName in _departing.keys():
		var state: Dictionary = _departing[id]
		state.time += delta
		var guest: Node3D = state.node
		if state.time > 1.3:
			guest.queue_free()
			_departing.erase(id)
			continue
		guest.position.x += delta * (1.0 if state.reaction == &"happy" else -1.0)
		guest.position.z -= delta * 0.4
		guest.get_node("Leg1").rotation.x = sin(state.time*10.0)*0.3
		guest.get_node("Leg-1").rotation.x = -sin(state.time*10.0)*0.3
		guest.get_node("Arm1").position.y = 1.4 if state.reaction == &"happy" else 1.04
		guest.get_node("Arm1").rotation.z = -0.85 + sin(state.time*12.0)*0.2 if state.reaction == &"happy" else 0.12
		guest.get_node("Head").rotation.x = 0.16 if state.reaction != &"happy" else -0.06

func _make_guest(profile: StringName) -> Node3D:
	var guest: Node3D = ArtShapes.guest(QueueService.GUESTS.profiles[profile].color)
	var dark := ArtShapes.material(Color(0.035,0.045,0.065))
	if profile == &"courier":
		var orange := ArtShapes.material(Color(0.8,0.28,0.07))
		guest.get_node("Hat").material_override = orange
		ArtShapes.box(guest,"DeliveryBag",Vector3(0.52,0.52,0.30),Vector3(0,1.10,-0.28),orange)
		ArtShapes.box(guest,"CapBrim",Vector3(0.34,0.035,0.28),Vector3(0,1.76,0.10),dark)
		ArtShapes.box(guest,"Strap",Vector3(0.06,0.58,0.025),Vector3(-0.15,1.1,0.16),dark)
	elif profile == &"neighbour":
		ArtShapes.box(guest,"ShoppingBag",Vector3(0.27,0.33,0.12),Vector3(-0.38,0.57,0.08),ArtShapes.material(Color(0.38,0.24,0.13)))
		guest.get_node("Torso").scale.x = 1.15
		guest.get_node("Hat").scale.x = 1.3
		guest.get_node("Hat").material_override = ArtShapes.material(Color(0.52,0.34,0.20))
	elif profile == &"crispy":
		ArtShapes.box(guest,"GlassesBridge",Vector3(0.29,0.035,0.035),Vector3(0,1.65,0.19),dark)
		for side: int in [-1,1]:
			ArtShapes.box(guest,"Lens%d" % side,Vector3(0.11,0.09,0.035),Vector3(side*0.075,1.65,0.19),dark)
	return guest
