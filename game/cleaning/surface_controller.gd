class_name SurfaceController
extends Node

var _shift: ShiftController
var _marks: Node3D
var _last_snapshot: Dictionary = {}

func configure(shift: ShiftController) -> void:
	_shift = shift
	_marks = Node3D.new()
	_marks.name = "SurfaceDirt"
	shift.get_node("World").add_child(_marks)
	var area := KitchenFocusArea.new()
	area.name = "WorkSurface"
	area.station_id = &"work_surface"
	area.view_id = &"preparation"
	area.collision_layer = 2
	area.collision_mask = 0
	area.monitoring = false
	area.position = Vector3(0, 1.02, 0.4)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(7.8, 0.02, 1.9)
	collision.shape = shape
	area.add_child(collision)
	shift.get_node("World").add_child(area)
	shift.session.simulation_advanced.connect(func(_dt: float, _elapsed: float) -> void: refresh())

func refresh() -> void:
	var snapshot: Dictionary = _shift.preparation.model.dirt.snapshot()
	if snapshot == _last_snapshot: return
	_last_snapshot = snapshot
	for child: Node in _marks.get_children():
		_marks.remove_child(child)
		child.queue_free()
	for cell: Dictionary in snapshot.values():
		var mark := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.075, 0.012, 0.075)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.25, 0.12, 0.03)
		mesh.material = material
		mark.mesh = mesh
		mark.position = cell.position + Vector3(0, 0.009, 0)
		_marks.add_child(mark)
