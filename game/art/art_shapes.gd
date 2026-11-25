class_name ArtShapes
extends RefCounted

static func material(color: Color, metallic: float = 0.0, roughness: float = 0.8) -> StandardMaterial3D:
	var value := StandardMaterial3D.new()
	value.albedo_color = color
	value.metallic = metallic
	value.roughness = roughness
	return value

static func box(parent: Node3D, label: String, size: Vector3, position: Vector3, surface: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = surface
	node.position = position
	parent.add_child(node)
	return node

static func cylinder(parent: Node3D, label: String, radius: float, height: float, position: Vector3, surface: Material, segments: int = 10) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	node.mesh = mesh
	node.material_override = surface
	node.position = position
	parent.add_child(node)
	return node

static func bevel_board(size: Vector3, cut: float = 0.065) -> ArrayMesh:
	var x: float = size.x / 2.0
	var z: float = size.z / 2.0
	var outline: Array[Vector2] = [Vector2(-x+cut,-z), Vector2(x-cut,-z), Vector2(x,-z+cut), Vector2(x,z-cut), Vector2(x-cut,z), Vector2(-x+cut,z), Vector2(-x,z-cut), Vector2(-x,-z+cut)]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in range(outline.size()):
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index+1) % outline.size()]
		for point: Vector3 in [Vector3(0,size.y/2,0), Vector3(b.x,size.y/2,b.y), Vector3(a.x,size.y/2,a.y), Vector3(0,-size.y/2,0), Vector3(a.x,-size.y/2,a.y), Vector3(b.x,-size.y/2,b.y), Vector3(a.x,size.y/2,a.y), Vector3(b.x,size.y/2,b.y), Vector3(a.x,-size.y/2,a.y), Vector3(a.x,-size.y/2,a.y), Vector3(b.x,size.y/2,b.y), Vector3(b.x,-size.y/2,b.y)]:
			builder.add_vertex(point)
	builder.generate_normals()
	return builder.commit()

static func guest(color: Color, profile: StringName = &"normal") -> Node3D:
	var person := Node3D.new()
	var hooded: bool = profile != &"crispy"
	var skin := material(Color("#cb926f"))
	var coat := material(color)
	var seam := material(color.lightened(0.24))
	var lining := material(color.darkened(0.38))
	var trousers := material(Color("#292a31"))
	var soles := material(Color("#8e7d6a"))
	var hair := material(Color("#322520"))
	var eyes := material(Color("#292129"))
	var white := material(Color("#eebaa5"))
	var metal := material(Color("#b3a48d"), 0.35)
	for side: int in [-1, 1]:
		var leg := _joint(person, "Leg%d" % side, Vector3(side * 0.14, 0.67, 0))
		_facet(leg, "TrouserLeg", Vector3(0.25, 0.66, 0.28), Vector3(0, -0.28, 0), trousers)
		_facet(leg, "Boot", Vector3(0.24, 0.19, 0.38), Vector3(0, -0.55, 0.058), trousers)
		_facet(leg, "Sole", Vector3(0.24, 0.072, 0.38), Vector3(0, -0.635, 0.058), soles)
		var arm := _joint(person, "Arm%d" % side, Vector3(side * 0.29, 1.25, 0))
		arm.rotation.z = side * 0.07
		_facet(arm, "Sleeve", Vector3(0.26, 0.50, 0.28), Vector3(0, -0.20, 0), coat)
		_facet(arm, "Cuff", Vector3(0.17, 0.12, 0.18), Vector3(0, -0.40, 0), lining)
		_facet(arm, "Hand", Vector3(0.15, 0.17, 0.15), Vector3(0, -0.49, 0.01), skin)
	_facet(person, "Parka", Vector3(0.65, 0.69, 0.42), Vector3(0, 1.03, 0), coat)
	_facet(person, "Hem", Vector3(0.59, 0.19, 0.40), Vector3(0, 0.77, 0), lining)
	_facet(person, "Collar", Vector3(0.61, 0.25, 0.43), Vector3(0, 1.36, 0), seam)
	box(person, "Zip", Vector3(0.024, 0.50, 0.022), Vector3(0, 1.04, 0.21), lining)
	box(person, "ZipPull", Vector3(0.044, 0.065, 0.024), Vector3(0, 1.23, 0.232), metal)
	for side: int in [-1, 1]:
		var pocket := box(person, "Pocket%d" % side, Vector3(0.126, 0.023, 0.019),
			Vector3(side * 0.15, 0.95, 0.207), lining)
		pocket.rotation.z = side * 0.35
		if hooded:
			box(person, "Cord%d" % side, Vector3(0.016, 0.24, 0.018),
				Vector3(side * 0.114, 1.274, 0.22), seam)
	var head := _joint(person, "Head", Vector3(0, 1.58, 0.035))
	if hooded:
		_facet(head, "Hood", Vector3(0.59, 0.62, 0.49), Vector3(0, 0.089, -0.067), coat)
		_facet(head, "HoodOpening", Vector3(0.45, 0.49, 0.41), Vector3(0, 0.083, 0.025), lining)
	_facet(head, "Face", Vector3(0.39, 0.44, 0.35), Vector3(0, 0.055, 0.12), skin)
	for side: int in [-1, 1]:
		_facet(head, "Ear%d" % side, Vector3(0.079, 0.125, 0.092), Vector3(side * 0.17, 0.043, 0.121), skin)
		box(head, "EyeWhite%d" % side, Vector3(0.067, 0.038, 0.024), Vector3(side * 0.087, 0.093, 0.274), white)
		box(head, "Pupil%d" % side, Vector3(0.033, 0.045, 0.017), Vector3(side * 0.080, 0.093, 0.288), eyes)
		var brow := box(head, "Brow%d" % side, Vector3(0.078, 0.030, 0.033),
			Vector3(side * 0.086, 0.153, 0.262), hair)
		brow.rotation.z = -0.14 * side
	_facet(head, "Nose", Vector3(0.076, 0.094, 0.096), Vector3(0, 0.014, 0.29), skin)
	if profile == &"normal" or profile == &"crispy":
		_facet(head, "Beard", Vector3(0.32, 0.185, 0.158), Vector3(0, -0.085, 0.22), hair)
	if profile == &"crispy":
		_facet(head, "Beanie", Vector3(0.423, 0.29, 0.375), Vector3(0, 0.237, 0.095), lining)
		_facet(head, "BeanieCuff", Vector3(0.42, 0.09, 0.36), Vector3(0, 0.198, 0.107), seam)
	else:
		var fringe := _facet(head, "Fringe", Vector3(0.34, 0.14, 0.14), Vector3(0, 0.205, 0.21), hair)
		fringe.rotation.z = -0.23
	_facet(head, "Mouth", Vector3(0.093, 0.027, 0.015), Vector3(0, -0.073, 0.298), material(Color("#745044")))
	if profile == &"courier":
		_facet(person, "DeliveryBag", Vector3(0.58, 0.64, 0.36), Vector3(0, 1.08, -0.28), trousers)
		_facet(person, "BagFlap", Vector3(0.54, 0.24, 0.13), Vector3(0, 1.26, -0.46), seam)
		for side: int in [-1, 1]:
			box(person, "Strap%d" % side, Vector3(0.072, 0.52, 0.03), Vector3(side * 0.19, 1.11, 0.19), trousers)
	elif profile == &"neighbour":
		_facet(head, "Scarf", Vector3(0.46, 0.16, 0.41), Vector3(0, -0.16, 0.06), seam)
		_facet(person.get_node("Arm-1"), "Shopper", Vector3(0.25, 0.31, 0.15), Vector3(0, -0.65, 0.04),
			material(Color("#624d44")))
	return person


static func _joint(parent: Node3D, label: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = at
	parent.add_child(node)
	return node


static func _facet(parent: Node3D, label: String, size: Vector3, at: Vector3, surface: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 5
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.scale = size
	node.position = at
	node.material_override = surface
	parent.add_child(node)
	return node
