class_name KitchenArtSample
extends Node3D

func configure(kitchen: Node3D) -> void:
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
