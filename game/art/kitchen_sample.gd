class_name KitchenArtSample
extends Node3D

func configure(kitchen: Node3D) -> void:
	var steel: ShaderMaterial = preload("res://assets/materials/textured_steel.tres")
	kitchen.get_node("MainCounter/Surface").material_override = steel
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
	var palette: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")
	chunk.material = palette.food_material(&"chicken")
	multimesh.mesh = chunk
	multimesh.instance_count = 42
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for index: int in range(42):
		var basis := Basis(Vector3.UP, rng.randf_range(-PI,PI))
		multimesh.set_instance_transform(index, Transform3D(basis, Vector3(rng.randf_range(-0.25,0.25),rng.randf_range(-0.02,0.04),rng.randf_range(-0.18,0.18))))
	pieces.multimesh = multimesh
	container.add_child(pieces)
	_add_pendant_lights(kitchen)
	var guest: Node3D = GuestModel.create(&"normal", 0)
	guest.name = "SampleGuest"
	guest.position = kitchen.get_node("Room/GuestQueueStart").position
	add_child(guest)
	guest.hide() # Образец показывается только в художественной проверке.


func _add_pendant_lights(kitchen: Node3D) -> void:
	var ceiling: MeshInstance3D = kitchen.get_node("Room/Ceiling")
	var ceiling_height: float = ceiling.position.y + ceiling.get_aabb().position.y
	for index: int in [1, 2]:
		var board: Node3D = kitchen.get_node("Stations/Board%d" % index)
		var pendant := Node3D.new()
		pendant.name = "LeftPendant" if index == 1 else "RightPendant"
		pendant.position = Vector3(board.position.x, ceiling_height - 0.45, 0.50)
		add_child(pendant)
		pendant.add_child(preload("res://assets/models/kitchen/enamel_pendant.glb").instantiate())
		var light := SpotLight3D.new()
		light.name = "WorkLight"
		light.position.y = -0.13
		light.rotation_degrees.x = -90.0
		light.light_color = Color(1.0, 0.89, 0.75)
		light.light_energy = 0.38
		light.spot_range = 3.2
		light.spot_angle = 48.0
		pendant.add_child(light)
