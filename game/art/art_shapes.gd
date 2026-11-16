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

static func guest(color: Color) -> Node3D:
	var person := Node3D.new()
	var skin := material(Color(0.66,0.43,0.28))
	var coat := material(color)
	var trousers := material(Color(0.065,0.085,0.12))
	for side: int in [-1,1]:
		box(person, "Leg%d" % side, Vector3(0.13,0.63,0.17), Vector3(side*0.12,0.36,0), trousers)
		box(person, "Shoe%d" % side, Vector3(0.17,0.10,0.28), Vector3(side*0.12,0.05,0.045), trousers)
		var arm := box(person, "Arm%d" % side, Vector3(0.14,0.51,0.18), Vector3(side*0.31,1.04,0), coat)
		arm.rotation.z = side*0.08
		box(person, "Hand%d" % side, Vector3(0.12,0.12,0.13), Vector3(side*0.33,0.73,0), skin)
	box(person, "Torso", Vector3(0.47,0.65,0.29), Vector3(0,1.01,0), coat)
	cylinder(person, "Neck", 0.085, 0.15, Vector3(0,1.39,0), skin)
	var head := cylinder(person, "Head", 0.18, 0.35, Vector3(0,1.61,0), skin, 8)
	head.scale.z = 0.90
	cylinder(person, "Hat", 0.19, 0.14, Vector3(0,1.80,0), trousers, 8)
	var eyes := material(Color(0.025,0.025,0.03))
	for side: int in [-1,1]: box(person, "Eye%d" % side, Vector3(0.028,0.034,0.025), Vector3(side*0.065,1.65,0.163), eyes)
	box(person, "Nose", Vector3(0.045,0.075,0.055), Vector3(0,1.59,0.18), skin)
	return person
