class_name SurfaceController
extends Node

var _shift: ShiftController
var _marks: Node3D
var _supports: Array[MeshInstance3D] = []
var _outlines: Array[PackedVector2Array] = []
var _puddles: Dictionary[Vector3i, MeshInstance3D] = {}
var _material := StandardMaterial3D.new()

const TOP_GAP: float = 0.002
const PUDDLE_RADIUS: Vector2 = Vector2(0.058, 0.046)

func configure(shift: ShiftController) -> void:
	_shift = shift
	_marks = Node3D.new()
	_marks.name = "SurfaceDirt"
	shift.get_node("World").add_child(_marks)
	var kitchen: Node = shift.get_node("World/Kitchen")
	_supports = [kitchen.get_node("MainCounter/Surface"), kitchen.get_node("Stations/Board1/Board"), kitchen.get_node("Stations/Board2/Board")]
	for support: MeshInstance3D in _supports:
		_outlines.append(_top_outline(support.mesh))
	_material.albedo_color = Color(0.42, 0.19, 0.065)
	_material.roughness = 0.24
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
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


func aim_at(station_id: StringName) -> Dictionary:
	var surface_id: SurfaceDirt.Surface = SurfaceDirt.Surface.COUNTER
	match station_id:
		&"board_1": surface_id = SurfaceDirt.Surface.BOARD_1
		&"board_2": surface_id = SurfaceDirt.Surface.BOARD_2
	var point: Variant = _project_to_top(surface_id)
	if point == null and surface_id != SurfaceDirt.Surface.COUNTER:
		surface_id = SurfaceDirt.Surface.COUNTER
		point = _project_to_top(surface_id)
	return {} if point == null else {"position": point, "surface_id": surface_id}


func _project_to_top(surface_id: SurfaceDirt.Surface) -> Variant:
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	var cursor: Vector2 = _shift.interaction.pointer_position
	var support: MeshInstance3D = _supports[surface_id]
	var origin: Vector3 = support.to_local(camera.project_ray_origin(cursor))
	var direction: Vector3 = support.global_basis.inverse() * camera.project_ray_normal(cursor)
	var plane := Plane(Vector3.UP, support.mesh.get_aabb().end.y)
	var hit: Variant = plane.intersects_ray(origin, direction)
	if hit == null or not Geometry2D.is_point_in_polygon(Vector2(hit.x, hit.z), _outlines[surface_id]):
		return null
	return support.to_global(hit)


func refresh() -> void:
	var snapshot: Dictionary = _shift.preparation.model.dirt.snapshot()
	for key: Vector3i in _puddles.keys():
		if not snapshot.has(key) or _puddles[key].get_meta(&"deposit_position") != snapshot[key].position:
			_marks.remove_child(_puddles[key])
			_puddles[key].queue_free()
			_puddles.erase(key)
	for key: Vector3i in snapshot:
		if not _puddles.has(key):
			_draw_puddle(key, snapshot[key].position)


func _draw_puddle(key: Vector3i, position: Vector3) -> void:
	var support: MeshInstance3D = _supports[key.y]
	var local: Vector3 = support.to_local(position)
	var center := Vector2(local.x, local.z)
	var contour := PackedVector2Array()
	for index: int in range(24):
		var angle: float = TAU * index / 24.0
		var radius: float = 1.0 + 0.14 * sin(angle * 3.0 + key.x) + 0.09 * cos(angle * 5.0 + key.z)
		contour.append(center + Vector2.from_angle(angle) * PUDDLE_RADIUS * radius)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height: float = support.mesh.get_aabb().end.y + TOP_GAP
	var vertex_count: int = 0
	for polygon: PackedVector2Array in Geometry2D.intersect_polygons(contour, _outlines[key.y]):
		var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
		vertex_count += triangles.size()
		for index: int in triangles:
			var point: Vector2 = polygon[index]
			builder.set_normal(Vector3.UP)
			builder.add_vertex(Vector3(point.x, height, point.y))
	if vertex_count == 0:
		return
	var mesh: ArrayMesh = builder.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mark := MeshInstance3D.new()
	mark.mesh = mesh
	mark.material_override = _material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.set_meta(&"deposit_position", position)
	_marks.add_child(mark)
	mark.global_transform = support.global_transform
	_puddles[key] = mark


func _top_outline(mesh: Mesh) -> PackedVector2Array:
	var points := PackedVector2Array()
	var top: float = mesh.get_aabb().end.y
	for point: Vector3 in mesh.get_faces():
		if is_equal_approx(point.y, top):
			points.append(Vector2(point.x, point.z))
	var outline: PackedVector2Array = Geometry2D.convex_hull(points)
	if not outline.is_empty():
		outline.remove_at(outline.size() - 1) # convex_hull repeats the first vertex.
	return outline
