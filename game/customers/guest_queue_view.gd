class_name GuestQueueView
extends Node3D
var _shift: ShiftController
var _guests: Dictionary[StringName, Node3D] = {}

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
			var guest := Node3D.new()
			var body := MeshInstance3D.new()
			var capsule := CapsuleMesh.new()
			capsule.radius = 0.18
			capsule.height = 1.2
			body.mesh = capsule
			var material := StandardMaterial3D.new()
			material.albedo_color = QueueService.GUESTS.profiles[order.guest_type].color
			body.material_override = material
			body.position.y = 0.9
			guest.add_child(body)
			var label := Label3D.new()
			label.name = "Number"
			label.position.y = 1.7
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = 32
			guest.add_child(label)
			add_child(guest)
			_guests[order.id] = guest
		_guests[order.id].position = Vector3(-2.4 + index * 1.2, 0, -2.8)
		var label: Label3D = _guests[order.id].get_node("Number")
		var remaining: float = maxf(0.0, order.patience_seconds - (_shift.session.shift_elapsed_seconds - order.arrived_at))
		label.text = "%s №%s · %d с" % [QueueService.GUESTS.profiles[order.guest_type].name, order.id, ceili(remaining)]
	for id: StringName in _guests.keys():
		if id not in ids:
			_guests[id].queue_free()
			_guests.erase(id)
