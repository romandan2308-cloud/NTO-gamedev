extends Node3D

const TIERS: int = 6
const BRANCH_SEGMENTS: int = 28
const FIRST_TIER: float = 0.43
const TIER_STEP: float = 0.226
const BRANCH_HEIGHT: float = 0.58
const SHOULDER: float = 0.095
const ORNAMENT_COLORS: Array[Color] = [Color("#b42230"), Color("#e7ae49"), Color("#3c8eb6")]
const BULB_COLORS: Array[Color] = [Color("#ffd885"), Color("#a9feff"), Color("#ff876d"), Color("#ffaccf")]


func _ready() -> void:
	var pot := ArtShapes.cylinder(self, "Pot", 0.22, 0.27, Vector3.UP * 0.135, ArtShapes.material(Color("#802830"), 0.3, 0.4), 16)
	(pot.mesh as CylinderMesh).bottom_radius = 0.16
	var gold := ArtShapes.material(Color("#e5ad4e"), 0.48, 0.29)
	ArtShapes.cylinder(self, "PotRim", 0.227, 0.038, Vector3.UP * 0.262, gold, 16)
	ArtShapes.cylinder(self, "Trunk", 0.062, 0.34, Vector3.UP * 0.40, ArtShapes.material(Color("#4f3327")))
	_add_branches()
	_add_ornaments()
	_add_garland()
	_add_star(gold)


func _add_branches() -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier: int in TIERS:
		var base_y: float = FIRST_TIER + tier * TIER_STEP
		for segment: int in BRANCH_SEGMENTS:
			var angle: float = float(segment) * TAU / BRANCH_SEGMENTS
			var next: float = float(segment + 1) * TAU / BRANCH_SEGMENTS
			var a: Vector3 = _on_branches(tier, base_y, angle)
			var b: Vector3 = _on_branches(tier, base_y, next)
			var upper_a: Vector3 = _on_branches(tier, base_y + SHOULDER, angle)
			var upper_b: Vector3 = _on_branches(tier, base_y + SHOULDER, next)
			var tip := Vector3.UP * (base_y + BRANCH_HEIGHT)
			var green: Color = Color("#2f6041").lerp(Color("#447a4d"), 0.5 + 0.5 * sin(angle * 7.0 + tier))
			for vertex: Vector3 in [a, upper_a, b, b, upper_a, upper_b, upper_a, tip, upper_b]:
				builder.set_color(green if vertex.y > base_y + 0.01 else green.darkened(0.22))
				builder.add_vertex(vertex)
			for vertex: Vector3 in [Vector3.UP * (base_y + 0.027), a, b]:
				builder.set_color(green.darkened(0.32))
				builder.add_vertex(vertex)
	builder.generate_normals()
	var needles := ArtShapes.material(Color.WHITE, 0.0, 0.92)
	needles.vertex_color_use_as_albedo = true
	_add_mesh("Branches", builder.commit(), needles)


func _on_branches(tier: int, height: float, angle: float) -> Vector3:
	var relative: float = height - (FIRST_TIER + tier * TIER_STEP)
	var outline: float = 0.94 + 0.07 * sin(7.0 * angle + tier) + 0.03 * sin(3.0 * angle - tier)
	var profile: float = lerpf(1.0, 0.83, relative / SHOULDER) if relative < SHOULDER else 0.83 * (BRANCH_HEIGHT - relative) / (BRANCH_HEIGHT - SHOULDER)
	return _radial((0.65 - 0.086 * tier) * outline * profile, height, angle)


func _outside_crown(height: float, angle: float, offset: float) -> Vector3:
	var radius: float = 0.0
	for tier: int in TIERS:
		var bottom: float = FIRST_TIER + tier * TIER_STEP
		if height >= bottom and height <= bottom + BRANCH_HEIGHT:
			var point: Vector3 = _on_branches(tier, height, angle)
			radius = maxf(radius, Vector2(point.x, point.z).length())
	return _radial(radius + offset, height, angle)


func _add_ornaments() -> void:
	var batched: MultiMesh = _sphere_batch("Baubles", 24, 0.057, false)
	for index: int in batched.instance_count:
		var tier: int = floori(float(index) / 4.0)
		var angle: float = index * TAU / 4.0 + tier * 0.69 + 0.28
		var point: Vector3 = _outside_crown(FIRST_TIER + tier * TIER_STEP + 0.026, angle, 0.028)
		var scale_factor: float = lerpf(1.0, 0.75, float(tier) / (TIERS - 1))
		batched.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), point))
		batched.set_instance_color(index, ORNAMENT_COLORS[index % ORNAMENT_COLORS.size()])


func _add_garland() -> void:
	var wire := ImmediateMesh.new()
	wire.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, ArtShapes.material(Color("#243b2e")))
	var bulbs: MultiMesh = _sphere_batch("GarlandBulbs", 46, 0.028, true)
	for step: int in range(bulbs.instance_count * 3 - 2):
		var progress: float = float(step) / ((bulbs.instance_count - 1) * 3)
		var angle: float = 0.3 + progress * TAU * 4.2
		var height: float = lerpf(0.51, 1.90, progress) + sin(angle) * 0.016
		var point: Vector3 = _outside_crown(height, angle, 0.023)
		wire.surface_add_vertex(point)
		if step % 3 == 0:
			var index: int = floori(float(step) / 3.0)
			bulbs.set_instance_transform(index, Transform3D(Basis.IDENTITY, point))
			bulbs.set_instance_color(index, BULB_COLORS[index % BULB_COLORS.size()])
	wire.surface_end()
	_add_mesh("GarlandWire", wire, null).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.name = "GarlandGlow"
	light.position = Vector3(-0.22, 1.15, -0.14)
	light.light_color = Color("#ffc879")
	light.light_energy = 0.23
	light.omni_range = 1.25
	add_child(light)


func _add_star(gold: StandardMaterial3D) -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for index: int in 10:
			var a: Vector3 = _star_tip(index, side)
			var b: Vector3 = _star_tip(index + 1, side)
			for vertex: Vector3 in [Vector3(0.0, 0.0, side * 0.036), b, a]:
				builder.add_vertex(vertex)
	builder.generate_normals()
	var star_material := gold.duplicate() as StandardMaterial3D
	star_material.emission_enabled = true
	star_material.emission = Color("#bb7228")
	star_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("Star", builder.commit(), star_material).position.y = FIRST_TIER + (TIERS - 1) * TIER_STEP + BRANCH_HEIGHT + 0.027


func _star_tip(index: int, side: float) -> Vector3:
	var angle: float = side * float(index) * TAU / 10.0
	return Vector3(sin(angle), cos(angle), 0.0) * (0.138 if index % 2 == 0 else 0.061)


func _sphere_batch(label: String, count: int, radius: float, glows: bool) -> MultiMesh:
	var material := ArtShapes.material(Color.WHITE, 0.35, 0.24)
	material.vertex_color_use_as_albedo = true
	if glows:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = 2.0 * radius
	sphere.radial_segments = 12
	sphere.rings = 5
	sphere.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = sphere
	batch.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return batch


func _add_mesh(label: String, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = surface
	add_child(view)
	return view


func _radial(radius: float, height: float, angle: float) -> Vector3:
	return Vector3(cos(angle) * radius, height, sin(angle) * radius)
