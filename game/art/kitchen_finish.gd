class_name KitchenArtFinish
extends RefCounted

const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")

static func apply(kitchen: Node3D, art: Node3D) -> void:
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://assets/materials/wood.gdshader")
	var steel := ShaderMaterial.new()
	steel.shader = preload("res://assets/materials/steel.gdshader")
	var dark := ArtShapes.material(Color("#212529"), 0.56, 0.69)
	var cabinet := ArtShapes.material(Color(0.075,0.15,0.16),0.1,0.65)
	for path: String in ["MainCounter/Cabinet", "ServiceCounter/Cabinet"]: kitchen.get_node(path).material_override = cabinet
	for path: String in ["ServiceCounter/Surface", "Hood", "HoodDuct", "GrillBase"]: kitchen.get_node(path).material_override = steel
	var counter: MeshInstance3D = kitchen.get_node("MainCounter/Surface")
	var steel_edge := ArtShapes.material(Color("#556067"), 0.68, 0.4)
	ArtShapes.box(counter, "RolledFrontEdge", Vector3(7.92, 0.031, 0.042), Vector3(0, 0.056, 1.294), steel_edge)
	ArtShapes.box(counter, "FrontSeam", Vector3(7.91, 0.012, 0.016), Vector3(0, -0.057, 1.301), steel_edge)
	for index: int in [1, 2]:
		var board: MeshInstance3D = kitchen.get_node("Stations/Board%d/Board" % index)
		board.mesh = ArtShapes.bevel_board(Vector3(1.45, 0.08, 1.0))
		board.material_override = wood
		for side: float in [-1.0, 1.0]:
			ArtShapes.box(board, "Rivet", Vector3(0.020, 0.006, 0.024), Vector3(0.669 * side, 0.042, 0.36), dark)
	for side: int in range(4):
		var x: float = -3.0 + 2.0*side
		ArtShapes.box(art,"CabinetPanel%d" % side,Vector3(1.92,0.69,0.035),Vector3(x,0.48,1.57),cabinet)
		ArtShapes.box(art,"Handle%d" % side,Vector3(0.32,0.045,0.055),Vector3(x,0.71,1.61),steel)
	for station: Node in kitchen.get_node("Stations").get_children():
		if not station is KitchenFocusArea: continue
		var id: StringName = station.station_id
		if String(id).begins_with("grill_"):
			for child: Node in station.get_children():
				if child is MeshInstance3D: child.material_override = dark
		elif String(id).begins_with("delivery_"):
			for child: Node in station.get_children():
				if child is MeshInstance3D: child.material_override = steel
		elif id in [&"chicken",&"beef",&"cucumber",&"pickled_cucumber",&"carrot",&"fries", IngredientPalette.MYSTERY]:
			for child: Node in station.get_children():
				if child is MeshInstance3D and child.name in [&"Bottom",&"Front",&"Back",&"Left",&"Right"]: child.material_override = steel
			if id != &"chicken": _food(station, id)

static func _food(station: Node3D, id: StringName) -> void:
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
		slice.radial_segments = 10
		mesh = slice
	elif id in [&"carrot",&"beef"]:
		var chunk := PrismMesh.new()
		chunk.size = Vector3(0.025,0.035,0.15) if id == &"carrot" else Vector3(0.11,0.05,0.06)
		mesh = chunk
	else:
		var stick := BoxMesh.new()
		stick.size = Vector3(0.032,0.03,0.19)
		mesh = stick
	var material := ArtShapes.material(Color.WHITE)
	PALETTE.tint(material, id)
	mesh.material = material
	var pieces := MultiMeshInstance3D.new()
	pieces.name = "StyledFood"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 38
	var rng := RandomNumberGenerator.new()
	rng.seed = String(id).hash()
	for index: int in range(38):
		var basis := Basis(Vector3.UP,rng.randf_range(-PI,PI))
		mm.set_instance_transform(index,Transform3D(basis,Vector3(rng.randf_range(-0.24,0.24),rng.randf_range(-0.025,0.025),rng.randf_range(-0.17,0.17))))
	pieces.multimesh = mm
	station.add_child(pieces)
