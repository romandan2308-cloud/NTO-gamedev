class_name KitchenArtSample
extends Node3D

func configure(kitchen: Node3D) -> void:
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://assets/materials/wood.gdshader")
	var steel := ShaderMaterial.new()
	steel.shader = preload("res://assets/materials/steel.gdshader")
	kitchen.get_node("MainCounter/Surface").material_override = steel
	var board: MeshInstance3D = kitchen.get_node("Stations/Board1/Board")
	board.mesh = ArtShapes.bevel_board(Vector3(1.45,0.08,1.0))
	board.material_override = wood
	# Один фрагмент перед производством остальных моделей: не меняем picking.
	var details := Node3D.new()
	details.name = "Board1Details"
	kitchen.get_node("Stations/Board1").add_child(details)
	for side: int in [-1,1]:
		ArtShapes.box(details, "Rivet%d" % side, Vector3(0.018,0.005,0.025), Vector3(side*0.67,0.042,0.36), ArtShapes.material(Color(0.12,0.07,0.03)))
	var neon: Label3D = kitchen.get_node("Room/Sign")
	neon.modulate = Color(1.0,0.57,0.17)
	neon.no_depth_test = false
	var sign_back := ArtShapes.box(self, "SignFrame", Vector3(4.5,0.48,0.06), Vector3(1.3,3.23,-3.49), ArtShapes.material(Color(0.03,0.04,0.06)))
	sign_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Законченный образец продукта в первой гастроёмкости.
	var container: Node3D = kitchen.get_node("Stations/Ingredient_chicken")
	for child: Node in container.get_children():
		if child is MeshInstance3D and (child.name == "Contents" or String(child.name).begins_with("Portion")): child.hide()
	var pieces := MultiMeshInstance3D.new()
	pieces.name = "ChickenPieces"
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var chunk := PrismMesh.new()
	chunk.size = Vector3(0.10,0.055,0.045)
	var chicken := ArtShapes.material(Color.WHITE)
	var palette: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")
	palette.tint(chicken, &"chicken")
	chunk.material = chicken
	multimesh.mesh = chunk
	multimesh.instance_count = 42
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for index: int in range(42):
		var basis := Basis(Vector3.UP, rng.randf_range(-PI,PI))
		multimesh.set_instance_transform(index, Transform3D(basis, Vector3(rng.randf_range(-0.25,0.25),rng.randf_range(-0.02,0.04),rng.randf_range(-0.18,0.18))))
	pieces.multimesh = multimesh
	container.add_child(pieces)
	_add_pendant_lights()
	var guest: Node3D = ArtShapes.guest(Color(0.14,0.28,0.32))
	guest.name = "SampleGuest"
	guest.position = Vector3(-2.4,0,-2.8)
	add_child(guest)
	guest.hide() # Образец показывается только в художественной проверке.


func _add_pendant_lights() -> void:
	var shade := ArtShapes.material(Color(0.075, 0.095, 0.11), 0.3)
	var glow := ArtShapes.material(Color(1.0, 0.65, 0.24))
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.55, 0.15)
	glow.emission_energy_multiplier = 1.5
	for x: float in [-1.7, 1.7]:
		var pendant := Node3D.new()
		pendant.name = "LeftPendant" if x < 0.0 else "RightPendant"
		pendant.position = Vector3(x, 3.55, 0.0)
		add_child(pendant)
		var lamp := ArtShapes.cylinder(pendant, "Shade", 0.28, 0.18, Vector3.ZERO, shade)
		(lamp.mesh as CylinderMesh).top_radius = 0.13
		ArtShapes.cylinder(pendant, "Glow", 0.24, 0.025, Vector3(0, -0.10, 0), glow)
		ArtShapes.cylinder(pendant, "Cord", 0.012, 0.36, Vector3(0, 0.27, 0), shade)
		var light := SpotLight3D.new()
		light.name = "WorkLight"
		light.position.y = -0.13
		light.rotation_degrees.x = -90.0
		light.light_color = Color(1.0, 0.75, 0.46)
		light.light_energy = 0.38
		light.spot_range = 3.2
		light.spot_angle = 48.0
		pendant.add_child(light)
