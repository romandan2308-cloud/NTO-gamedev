class_name SurfaceController
extends Node

var _shift: ShiftController
var _marks: Node3D
var _supports: Array[MeshInstance3D] = []
var _outlines: Array[PackedVector2Array] = []
var _materials: Dictionary[StringName, StandardMaterial3D] = {}
var _liquids: Dictionary[StringName, bool] = {}

const TOP_GAP: float = 0.002
const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")
const COUNTERS: Array[SurfaceDirt.Surface] = [
	SurfaceDirt.Surface.COUNTER, SurfaceDirt.Surface.LAVASH_COUNTER,
	SurfaceDirt.Surface.GRILL_COUNTER, SurfaceDirt.Surface.SERVICE_COUNTER,
]


func configure(shift: ShiftController) -> void:
	_shift = shift
	_marks = Node3D.new()
	_marks.name = "SurfaceDirt"
	shift.get_node("World").add_child(_marks)
	var kitchen: Node = shift.get_node("World/Kitchen")
	_supports = [
		kitchen.get_node("MainCounter/Surface"), kitchen.get_node("Stations/Board1/Board"),
		kitchen.get_node("Stations/Board2/Board"), shift.get_node("World/Floor/Mesh"),
		kitchen.get_node("LavashCounter/Surface"), kitchen.get_node("GrillCounter/Surface"),
		kitchen.get_node("ServiceCounter/Surface"),
	]
	for support: MeshInstance3D in _supports:
		_outlines.append(_top_outline(support.mesh))
	for surface_id: SurfaceDirt.Surface in COUNTERS:
		_add_counter_area(_supports[surface_id])
	shift.preparation.model.dirt.spilled.connect(_draw_spill)


func _add_counter_area(counter: MeshInstance3D) -> void:
	var area := KitchenFocusArea.new()
	area.name = "WorkSurface"
	area.station_id = &"work_surface"
	area.collision_layer = 2
	area.collision_mask = 0
	area.monitoring = false
	var bounds: AABB = counter.mesh.get_aabb()
	var top: Vector3 = bounds.get_center()
	top.y = bounds.end.y - 0.01
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(bounds.size.x, 0.02, bounds.size.z)
	collision.shape = shape
	area.add_child(collision)
	_shift.get_node("World").add_child(area)
	area.global_transform = counter.global_transform.translated_local(top)


func aim_at(station_id: StringName) -> Dictionary:
	var surface_id: SurfaceDirt.Surface = SurfaceDirt.Surface.COUNTER
	match station_id:
		&"board_1": surface_id = SurfaceDirt.Surface.BOARD_1
		&"board_2": surface_id = SurfaceDirt.Surface.BOARD_2
	if surface_id != SurfaceDirt.Surface.COUNTER:
		var board_point: Variant = _project_to_top(surface_id)
		if board_point != null:
			return {"position": board_point, "surface_id": surface_id}
	for counter_id: SurfaceDirt.Surface in COUNTERS:
		var point: Variant = _project_to_top(counter_id)
		if point != null:
			return {"position": point, "surface_id": counter_id}
	return {}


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


func scatter(lost: Dictionary, source: Vector3, push: Vector3) -> void:
	var random := RandomNumberGenerator.new()
	for ingredient: StringName in lost:
		# Limit particle counts per shake while representing every lost ingredient.
		var count: int = clampi(ceili(lost[ingredient] / 4.0), 1, 6)
		for index: int in count:
			var horizontal: Vector3 = source + push * random.randf_range(0.12, 0.53)
			horizontal += Vector3(random.randf_range(-0.17, 0.17), 0, random.randf_range(-0.17, 0.17))
			var hit: Dictionary = _landing_under(horizontal)
			_shift.preparation.model.dirt.deposit(ingredient, lost[ingredient] / count, hit.position, hit.surface, source)


func _landing_under(at: Vector3) -> Dictionary:
	for index: int in [SurfaceDirt.Surface.BOARD_1, SurfaceDirt.Surface.BOARD_2] + COUNTERS:
		var support: MeshInstance3D = _supports[index]
		var local: Vector3 = support.to_local(at)
		var top: float = support.mesh.get_aabb().end.y
		if local.y >= top - 0.04 and Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), _outlines[index]):
			local.y = top
			return {"position": support.to_global(local), "surface": index}
	var floor_mesh: MeshInstance3D = _supports[SurfaceDirt.Surface.FLOOR]
	var floor_bounds: AABB = floor_mesh.mesh.get_aabb()
	var point: Vector3 = floor_mesh.to_local(at)
	point.x = clampf(point.x, floor_bounds.position.x + 0.08, floor_bounds.end.x - 0.08)
	point.y = floor_bounds.end.y
	point.z = clampf(point.z, floor_bounds.position.z + 0.08, floor_bounds.end.z - 0.08)
	return {"position": floor_mesh.to_global(point), "surface": SurfaceDirt.Surface.FLOOR}


func _draw_spill(ingredient: StringName, position: Vector3, key: Vector3i, layer: int, launch_from: Vector3) -> void:
	var support: MeshInstance3D = _supports[key.y]
	var local: Vector3 = support.to_local(position)
	var center := Vector2(local.x, local.z)
	# Only valid aiming intersections can create marks on this surface.
	if not Geometry2D.is_point_in_polygon(center, _outlines[key.y]):
		return
	if not _materials.has(ingredient):
		var material := StandardMaterial3D.new()
		PALETTE.tint(material, ingredient)
		_liquids[ingredient] = _shift.preparation.model.source(ingredient).category == &"sauce"
		material.roughness = 0.22 if _liquids[ingredient] else 0.78
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[ingredient] = material
	var liquid: bool = _liquids[ingredient]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(key.x, key.y, key.z, ingredient.hash()))
	var angle: float = rng.randf_range(-PI, PI)
	var group := Node3D.new()
	group.set_meta(&"ingredient", ingredient)
	group.set_meta(&"surface", key.y)
	_marks.add_child(group)
	group.global_transform = support.global_transform
	var height: float = support.mesh.get_aabb().end.y + TOP_GAP + 0.0003 * layer
	var radius := Vector2(0.065, 0.042) if liquid else Vector2(0.030, 0.024)
	var launched: bool = launch_from.is_finite()
	var launch: Vector3 = group.to_local(launch_from) if launched else Vector3.ZERO
	var drift: Vector2 = Vector2(launch.x, launch.z) - center if launched else Vector2.ZERO
	var drop: float = maxf(0.12, launch.y - height) if launched else 0.0
	_draw_mark(group, center, drift, radius * rng.randf_range(0.82, 1.17), angle, key.y, height,
		_materials[ingredient], liquid, rng, drop)
	if launched:
		return
	# Droplets and crumbs land at their own points, with slightly different flight times.
	for index: int in range(2 if liquid else 4):
		var spacing: float = rng.randf_range(0.030, 0.074) if liquid else rng.randf_range(0.019, 0.063)
		var landing: Vector2 = center + Vector2.from_angle(angle + index * 2.4) * spacing
		if Geometry2D.is_point_in_polygon(landing, _outlines[key.y]):
			var size := Vector2(0.010, 0.008) if liquid else Vector2(0.017, 0.011)
			_draw_mark(group, landing, center - landing, size * rng.randf_range(0.65, 1.4), angle + index, key.y, height + 0.0001 * (index + 1),
				_materials[ingredient], liquid, rng)


func _draw_mark(group: Node3D, center: Vector2, launch_offset: Vector2, radius: Vector2, angle: float, surface: int, height: float,
		material: StandardMaterial3D, liquid: bool, rng: RandomNumberGenerator, drop: float = 0.0) -> void:
	var contour := PackedVector2Array()
	if liquid:
		contour = SpillMark.liquid_contour(center, radius, angle, rng)
	else:
		var segments: int = rng.randi_range(5, 9)
		for index: int in range(segments):
			var t: float = TAU * index / segments
			var edge: float = rng.randf_range(0.63, 1.25)
			contour.append(center + (Vector2.from_angle(t) * radius * edge).rotated(angle))
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertex_count: int = 0
	var thickness: float = 0.0 if liquid else minf(radius.x, radius.y) * 0.35
	for polygon: PackedVector2Array in Geometry2D.intersect_polygons(contour, _outlines[surface]):
		var vertices: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
		vertex_count += vertices.size()
		for index: int in vertices:
			var point: Vector2 = polygon[index] - center
			builder.set_normal(Vector3.UP)
			builder.add_vertex(Vector3(point.x, thickness, point.y))
		if thickness > 0.0:
			for index: int in range(polygon.size()):
				var a: Vector2 = polygon[index] - center
				var b: Vector2 = polygon[(index + 1) % polygon.size()] - center
				var from := Vector3(a.x, 0.0, a.y)
				var to := Vector3(b.x, 0.0, b.y)
				var up := Vector3.UP * thickness
				var normal: Vector3 = (to - from).cross(Vector3.UP).normalized()
				for vertex: Vector3 in [from, to, to + up, from, to + up, from + up]:
					builder.set_normal(normal)
					builder.add_vertex(vertex)
	if vertex_count == 0:
		return
	var mark := SpillMark.new()
	mark.mesh = builder.commit()
	mark.material_override = material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(mark)
	var landing := Vector3(center.x, height, center.y)
	var offset := Vector3(launch_offset.x, 0.0, launch_offset.y)
	if liquid:
		mark.launch_liquid(landing, offset, rng)
	else:
		mark.launch(landing, offset, drop if drop > 0.0 else rng.randf_range(0.16, 0.26), rng.randf_range(0.17, 0.32), 0.0)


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
