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
