extends Node3D

const WALL_INSET: float = 0.22
const CEILING_GAP: float = 0.045
const SPAN_LENGTH: float = 1.48
const SAG: float = 0.21
const SPAN_SEGMENTS: int = 12
const CABLE_SIDES: int = 6
const CABLE_RADIUS: float = 0.012
const BULBS_PER_SPAN: int = 5
const COLORS: Array[Color] = [Color("#ffce74"), Color("#ff8882"), Color("#93e6f7"), Color("#aaf2a5"), Color("#f0abef")]


func _ready() -> void:
	var ceiling: MeshInstance3D = get_parent()
	var bounds: AABB = ceiling.get_aabb()
	var left: float = bounds.position.x + WALL_INSET
	var right: float = bounds.end.x - WALL_INSET
	var back: float = bounds.position.z + WALL_INSET
	var front: float = bounds.end.z - WALL_INSET
	var height: float = bounds.position.y - CEILING_GAP
	var corners: Array[Vector3] = [Vector3(left, height, back), Vector3(right, height, back),
		Vector3(right, height, front), Vector3(left, height, front)]
	var wire_material := ArtShapes.material(Color("#31483b"), 0.05, 0.8)
	var cable := SurfaceTool.new()
	cable.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulbs: Array[Vector3] = []
	var hooks: Array[Vector3] = []
	for side: int in corners.size():
		var start: Vector3 = corners[side]
		var end: Vector3 = corners[(side + 1) % corners.size()]
		var spans: int = ceili(start.distance_to(end) / SPAN_LENGTH)
		var lateral: Vector3 = (end - start).normalized().cross(Vector3.UP)
		for span: int in spans:
			var a: Vector3 = start.lerp(end, float(span) / spans)
			var b: Vector3 = start.lerp(end, float(span + 1) / spans)
			hooks.append(a + Vector3.UP * CEILING_GAP * 0.5)
			_add_span(cable, bulbs, a, b, lateral)
	_add_strand(cable, wire_material)
	var hook := CylinderMesh.new()
	hook.top_radius = 0.021
	hook.bottom_radius = 0.015
	hook.height = CEILING_GAP + 0.014
	hook.radial_segments = 6
	hook.material = wire_material
	_add_batch("CeilingClips", hook, hooks)
	var bulb := SphereMesh.new()
	bulb.radius = 0.036
	bulb.height = 0.087
	bulb.radial_segments = 10
	bulb.rings = 5
	var light := ArtShapes.material(Color.WHITE)
	light.vertex_color_use_as_albedo = true
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb.material = light
	_add_batch("Bulbs", bulb, bulbs, COLORS)


func _add_span(mesh: SurfaceTool, bulbs: Array[Vector3], start: Vector3, end: Vector3, lateral: Vector3) -> void:
	var previous: Vector3 = start
	for step: int in range(1, SPAN_SEGMENTS + 1):
		var point: Vector3 = _sag_point(start, end, float(step) / SPAN_SEGMENTS)
		for side: int in CABLE_SIDES:
			var a: Vector3 = _cable_offset(lateral, side)
			var b: Vector3 = _cable_offset(lateral, side + 1)
			for vertex: Vector3 in [previous + a, point + a, previous + b, previous + b, point + a, point + b]:
				mesh.add_vertex(vertex)
		previous = point
	for index: int in range(1, BULBS_PER_SPAN + 1):
		var point: Vector3 = _sag_point(start, end, float(index) / (BULBS_PER_SPAN + 1))
		bulbs.append(point + Vector3.DOWN * 0.036)


func _sag_point(start: Vector3, end: Vector3, t: float) -> Vector3:
	return start.lerp(end, t) + Vector3.DOWN * (SAG * sin(PI * t))


func _cable_offset(lateral: Vector3, side: int) -> Vector3:
	var angle: float = TAU * float(side) / CABLE_SIDES
	return (cos(angle) * lateral + sin(angle) * Vector3.UP) * CABLE_RADIUS


func _add_strand(builder: SurfaceTool, material: StandardMaterial3D) -> void:
	builder.generate_normals()
	var strand := MeshInstance3D.new()
	strand.name = "Strand"
	strand.mesh = builder.commit()
	strand.material_override = material
	strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strand)


func _add_batch(label: String, mesh: PrimitiveMesh, points: Array[Vector3], colors: Array[Color] = []) -> void:
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_colors = not colors.is_empty()
	group.mesh = mesh
	group.instance_count = points.size()
	for index: int in points.size():
		group.set_instance_transform(index, Transform3D(Basis.IDENTITY, points[index]))
		if group.use_colors:
			group.set_instance_color(index, colors[index % colors.size()])
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = group
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
