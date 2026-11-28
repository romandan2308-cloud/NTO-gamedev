class_name KitchenSolids
extends RefCounted


static func apply(kitchen: Node3D) -> void:
	var paths: Array[String] = ["MainCounter/Cabinet", "ServiceCounter/Cabinet", "LavashCounter/Cabinet", "GrillCounter/Cabinet", "Room/FrontWall", "GrillBase", "Room/BackWall", "Room/BackWallTop", "Room/BackWallLeft", "Room/BackWallRight", "Room/LeftWall", "Room/RightWall", "Room/Window", "Room/RightWallRear", "Room/RightWallLintel"]
	for number: int in [1, 2]:
		paths.append("Stations/Board%d/Board" % number)
		paths.append("Stations/Grill%d/Plate" % number)
		for part: String in ["Bottom", "Front", "Back", "Left", "Right"]:
			paths.append("Stations/Delivery%d/%s" % [number, part])
	for path: String in paths:
		var mesh: MeshInstance3D = kitchen.get_node(path)
		var bounds: AABB = mesh.mesh.get_aabb()
		var body := StaticBody3D.new()
		body.name = "DishSolid"
		body.collision_layer = 1
		body.collision_mask = 4
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = bounds.size
		collision.shape = box
		collision.position = bounds.get_center()
		body.add_child(collision)
		mesh.add_child(body)
