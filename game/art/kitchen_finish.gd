class_name KitchenArtFinish
extends RefCounted

const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")
const PILE_GRID := Vector2i(6, 5)
const PILE_LAYERS: int = 6

static func apply(kitchen: Node3D) -> Dictionary[StringName, MultiMesh]:
	var food: Dictionary[StringName, MultiMesh] = {}
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://assets/materials/wood.gdshader")
	wood.set_shader_parameter("beech", preload("res://assets/textures/kitchen/beech.jpg"))
	var steel: ShaderMaterial = preload("res://assets/materials/textured_steel.tres")
	var dark := ArtShapes.material(Color("#212529"), 0.56, 0.69)
	var cabinet := ArtShapes.material(Color(0.075,0.15,0.16),0.1,0.65)
	var counter: MeshInstance3D = kitchen.get_node("MainCounter/Surface")
	var steel_edge := ArtShapes.material(Color("#556067"), 0.68, 0.4)
	var hood: MeshInstance3D = kitchen.get_node("Hood")
	var bottom: float = hood.get_aabb().position.y
	ArtShapes.box(hood, "FilterRecess", Vector3(1.92, 0.025, 1.04), Vector3(0, bottom, 0), dark)
	for i: int in 14:
		var baffle := ArtShapes.box(hood, "FilterBlade%d" % i, Vector3(0.09, 0.033, 0.98),
			Vector3((i - 6.5) * 0.132, bottom - 0.021, 0), steel)
		baffle.rotation.z = 0.22
	var top_size: Vector3 = counter.get_aabb().size
	ArtShapes.box(counter, "RolledFrontEdge", Vector3(top_size.x - 0.08, 0.031, 0.042), Vector3(0, 0.056, top_size.z * 0.5 - 0.006), steel_edge)
	ArtShapes.box(counter, "FrontSeam", Vector3(top_size.x - 0.09, 0.012, 0.016), Vector3(0, -0.057, top_size.z * 0.5 + 0.001), steel_edge)
	for name: String in ["MainCounter", "ServiceCounter", "LavashCounter", "GrillCounter"]:
		kitchen.get_node(name + "/Cabinet").material_override = cabinet
		kitchen.get_node(name + "/Surface").material_override = steel
	for path: String in ["Hood", "HoodDuct", "GrillBase"]:
		kitchen.get_node(path).material_override = steel
	for index: int in [1, 2]:
		var board: MeshInstance3D = kitchen.get_node("Stations/Board%d/Board" % index)
		board.mesh = ArtShapes.bevel_board(Vector3(1.45, 0.08, 1.0))
		board.material_override = wood
		for side: float in [-1.0, 1.0]:
			ArtShapes.box(board, "Rivet", Vector3(0.020, 0.006, 0.024), Vector3(0.669 * side, 0.042, 0.36), dark)
	var cabinet_mesh: MeshInstance3D = kitchen.get_node("MainCounter/Cabinet")
	var cabinet_size: Vector3 = cabinet_mesh.get_aabb().size
	var panel_width: float = cabinet_size.x / 3.0
	for index: int in range(3):
		var x: float = panel_width * (index - 1)
		ArtShapes.box(cabinet_mesh, "CabinetPanel%d" % index, Vector3(panel_width - 0.08, 0.69, 0.035), Vector3(x, 0.03, cabinet_size.z * 0.5), cabinet)
		ArtShapes.box(cabinet_mesh, "Handle%d" % index, Vector3(0.32, 0.045, 0.055), Vector3(x, 0.26, cabinet_size.z * 0.5 + 0.04), steel)
	for station: Node in kitchen.get_node("Stations").get_children():
		if not station is KitchenFocusArea: continue
		var id: StringName = station.station_id
		if id in [&"plain_lavash", &"cheese_lavash"]:
			var bread := ArtShapes.material(Color.WHITE if id == &"plain_lavash" else Color("#efc17e"))
			bread.albedo_texture = preload("res://assets/textures/kitchen/flatbread.jpg")
			for sheet: Node in station.get_children():
				if sheet is MeshInstance3D and String(sheet.name).begins_with("Sheet"):
					sheet.material_override = bread
		elif String(id).begins_with("grill_"):
			for child: Node in station.get_children():
				if child is MeshInstance3D: child.material_override = dark
		elif String(id).begins_with("delivery_"):
			for child: Node in station.get_children():
				if child is MeshInstance3D: child.material_override = steel
		elif id in [&"chicken",&"beef",&"cucumber",&"pickled_cucumber",&"carrot",&"fries", IngredientPalette.MYSTERY]:
			for child: Node in station.get_children():
				if child is MeshInstance3D and child.name in [&"Bottom",&"Front",&"Back",&"Left",&"Right"]: child.material_override = steel
			for edge_name: String in ["Front", "Back", "Left", "Right"]:
				var wall: MeshInstance3D = station.get_node(edge_name)
				var wall_size := wall.get_aabb().size
				var rim := ArtShapes.cylinder(wall, "RolledLip", 0.013, maxf(wall_size.x, wall_size.z),
					Vector3.UP * wall_size.y * 0.5, steel_edge, 12)
				if wall_size.x > wall_size.z:
					rim.rotation.z = PI / 2
				else:
					rim.rotation.x = PI / 2
			food[id] = _food(station, id)
	return food

static func _food(station: Node3D, id: StringName) -> MultiMesh:
	for child: Node in station.get_children():
		if child is MeshInstance3D and (child.name == "Contents" or String(child.name).begins_with("Portion")): child.hide()
	var mesh: PrimitiveMesh
	if id == IngredientPalette.MYSTERY:
		var piece := SphereMesh.new()
		piece.radius = 0.048
		piece.height = 0.071
		piece.radial_segments = 6
		piece.rings = 3
		mesh = piece
		var lamp: OmniLight3D = PALETTE.mystery_light()
		lamp.position.y = 0.14
		station.add_child(lamp)
	elif id in [&"cucumber",&"pickled_cucumber"]:
		var slice := CylinderMesh.new()
		slice.top_radius = 0.055
		slice.bottom_radius = 0.055
		slice.height = 0.018
		slice.radial_segments = 24
		slice.rings = 0
		mesh = slice
	elif id in [&"carrot", &"beef", &"chicken"]:
		var chunk := PrismMesh.new()
		chunk.size = Vector3(0.025,0.035,0.15) if id == &"carrot" else Vector3(0.11,0.05,0.06)
		mesh = chunk
	else:
		var stick := BoxMesh.new()
		stick.size = Vector3(0.032,0.03,0.19)
		mesh = stick
	mesh.material = PALETTE.food_material(id)
	var pieces := MultiMeshInstance3D.new()
	pieces.name = "StyledFood"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var per_layer: int = PILE_GRID.x * PILE_GRID.y
	mm.instance_count = per_layer * PILE_LAYERS
	var bottom: MeshInstance3D = station.get_node("Bottom")
	var floor_y: float = bottom.position.y + bottom.get_aabb().end.y
	var piece_size: Vector3 = mesh.get_aabb().size
	var piece_radius: float = Vector2(piece_size.x, piece_size.z).length() * 0.54
	var footprint: Vector2 = Vector2(0.32, 0.26) - Vector2.ONE * piece_radius
	var layer_step: float = 0.024 + piece_size.y * 0.37
	var rng := RandomNumberGenerator.new()
	rng.seed = String(id).hash()
	for layer: int in PILE_LAYERS:
		var height: float = floor_y + piece_size.y * 0.58 + layer * layer_step
		var taper: float = lerpf(1.0, 0.67, pow(float(layer) / (PILE_LAYERS - 1), 2.0))
		for index: int in per_layer:
			# Distribute successive pieces across the layer so the pile thins evenly.
			var cell: int = (index * 7 + layer * 11) % per_layer
			var grid := Vector2(cell % PILE_GRID.x, floorf(float(cell) / PILE_GRID.x))
			var jitter := Vector2(rng.randf_range(0.10, 0.90), rng.randf_range(0.10, 0.90))
			var point: Vector2 = ((grid + jitter) / Vector2(PILE_GRID) * 2.0 - Vector2.ONE) * footprint * taper
			var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).rotated(Vector3.RIGHT, rng.randf_range(-0.21, 0.21))
			basis = basis.scaled(Vector3.ONE * rng.randf_range(0.81, 1.08))
			var position := Vector3(point.x, height + rng.randf_range(-0.004, 0.008), point.y)
			mm.set_instance_transform(layer * per_layer + index, Transform3D(basis, position))
	pieces.multimesh = mm
	station.add_child(pieces)
	return mm
