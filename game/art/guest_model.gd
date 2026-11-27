class_name GuestModel
extends RefCounted

enum Look { HOODIE, BEANIE, COMMUTER, WORKER, COURIER, NEIGHBOUR, CRISPY }
enum Hat { HOOD, KNIT, HAIR, CAP, HELMET, SCARF }
const EVERYDAY: Array[int] = [Look.HOODIE, Look.COMMUTER, Look.BEANIE, Look.WORKER]
const NAMED: Dictionary = {&"courier": Look.COURIER, &"neighbour": Look.NEIGHBOUR, &"crispy": Look.CRISPY}
const STYLES: Dictionary = {
	Look.HOODIE: {"hat": Hat.HOOD, "coat": "#353044", "accent": "#b1a4a5", "skin": "#c7997a", "hair": "#322226", "scale": Vector3(0.90, 1.03, 0.90), "face": Vector3(0.31, 0.43, 0.29)},
	Look.BEANIE: {"hat": Hat.KNIT, "coat": "#404f49", "accent": "#8a8371", "skin": "#ab7961", "hair": "#372b28", "scale": Vector3(1.14, 0.98, 1.12), "face": Vector3(0.37, 0.37, 0.32)},
	Look.COMMUTER: {"hat": Hat.HAIR, "coat": "#2b5d67", "accent": "#dab6a4", "skin": "#a9765b", "hair": "#392629", "scale": Vector3(0.89, 0.95, 0.89), "face": Vector3(0.30, 0.39, 0.30)},
	Look.WORKER: {"hat": Hat.CAP, "coat": "#595f82", "accent": "#aa8a78", "skin": "#cd9e80", "hair": "#5e4136", "scale": Vector3(1.00, 1.08, 1.02), "face": Vector3(0.33, 0.42, 0.30)},
	Look.COURIER: {"hat": Hat.HELMET, "coat": "#cb881a", "accent": "#e8d9be", "skin": "#ba8669", "hair": "#342b2a", "scale": Vector3(0.98, 1.05, 0.97), "face": Vector3(0.32, 0.41, 0.29)},
	Look.NEIGHBOUR: {"hat": Hat.SCARF, "coat": "#773d4d", "accent": "#bd737b", "skin": "#bb846c", "hair": "#a58e82", "scale": Vector3(1.09, 0.93, 1.14), "face": Vector3(0.36, 0.37, 0.32)},
	Look.CRISPY: {"hat": Hat.HOOD, "coat": "#303844", "accent": "#bfb7ab", "skin": "#cd9d81", "hair": "#302525", "scale": Vector3(0.91, 1.11, 0.94), "face": Vector3(0.32, 0.43, 0.29)},
}


static func create(profile: StringName, sequence: int) -> Node3D:
	var look: int = NAMED.get(profile, EVERYDAY[posmod(sequence, EVERYDAY.size())])
	var style: Dictionary = STYLES[look]
	var person := Node3D.new()
	person.scale = Vector3(style.scale) * 1.2
	person.set_meta(&"look", look)
	var coat := ArtShapes.material(Color(style.coat))
	var accent := ArtShapes.material(Color(style.accent))
	for fabric: StandardMaterial3D in [coat, accent]:
		fabric.albedo_texture = preload("res://assets/textures/kitchen/twill.png")
		fabric.uv1_triplanar = true
		fabric.uv1_scale = Vector3.ONE * 3.5
		fabric.roughness = 0.93
	var skin := ArtShapes.material(Color(style.skin), 0.0, 0.67)
	var hair := ArtShapes.material(Color(style.hair))
	var dark := ArtShapes.material(Color("#292a30"))
	_build_body(person, look, coat, accent, skin, dark)

	var head := _joint(person, "Head", Vector3(0, 1.56, 0.065))
	var face: Vector3 = style.face
	_build_head(head, look, face, skin, hair, dark)
	_add_headwear(head, style.hat, face, coat, accent, hair, dark)
	return person


static func _build_body(person: Node3D, look: int, coat: StandardMaterial3D, accent: StandardMaterial3D,
		skin: Material, dark: Material) -> void:
	var lining := ArtShapes.material(coat.albedo_color.darkened(0.31))
	_shell(person, "Jacket", Vector3(0, 1.03, 0), [
		Vector3(-0.35, 0.247, 0.14), Vector3(-0.23, 0.277, 0.21),
		Vector3(0.15, 0.321, 0.204), Vector3(0.29, 0.269, 0.175), Vector3(0.35, 0.157, 0.14)], coat)
	_facet(person, "Collar", Vector3(0.50, 0.18, 0.39), Vector3(0, 1.355, -0.005), lining)
	ArtShapes.box(person, "Zip", Vector3(0.014, 0.57, 0.012), Vector3(0, 1.04, 0.218), lining)
	ArtShapes.box(person, "ZipPull", Vector3(0.033, 0.061, 0.020), Vector3(0, 1.245, 0.23), accent)
	for side: int in [-1, 1]:
		var leg := _joint(person, "Leg%d" % side, Vector3(side * 0.14, 0.67, 0))
		_facet(leg, "TrouserLeg", Vector3(0.24, 0.66, 0.26), Vector3(0, -0.28, 0), dark)
		_facet(leg, "Boot", Vector3(0.23, 0.19, 0.37), Vector3(0, -0.55, 0.058), dark)
		_facet(leg, "Sole", Vector3(0.24, 0.066, 0.38), Vector3(0, -0.635, 0.058), lining)
		var arm := _joint(person, "Arm%d" % side, Vector3(side * 0.275, 1.25, 0))
		arm.rotation.z = 0.12 * side
		_shell(arm, "Sleeve", Vector3(side * 0.034, -0.19, 0), [
			Vector3(-0.239, 0.079, 0.088), Vector3(-0.193, 0.098, 0.104),
			Vector3(-0.045, 0.104, 0.11), Vector3(0.008, 0.12, 0.124),
			Vector3(0.16, 0.126, 0.132), Vector3(0.245, 0.088, 0.102)], coat)
		_facet(arm, "Cuff", Vector3(0.153, 0.105, 0.16), Vector3(side * 0.057, -0.41, 0), lining)
		_facet(arm, "Hand", Vector3(0.139, 0.155, 0.15), Vector3(side * 0.048, -0.49, 0.023), dark if look == Look.COURIER else skin)
		var pocket := ArtShapes.box(person, "Pocket%d" % side, Vector3(0.115, 0.021, 0.012),
			Vector3(side * 0.144, 0.929, 0.186), lining)
		pocket.rotation.z = side * 0.34
	if look in [Look.HOODIE, Look.CRISPY]:
		for side: int in [-1, 1]:
			var cord := ArtShapes.box(person, "Cord%d" % side, Vector3(0.013, 0.23, 0.015),
				Vector3(side * 0.09, 1.28, 0.208), accent)
			cord.rotation.z = side * 0.15
	elif look == Look.COURIER:
		var bag := ArtShapes.box(person, "DeliveryPack", Vector3(0.54, 0.62, 0.34), Vector3(0, 1.08, -0.333), coat)
		ArtShapes.box(bag, "ReflectiveFlap", Vector3(0.49, 0.10, 0.022), Vector3(0, 0.197, -0.173), accent)
		for side: int in [-1, 1]:
			ArtShapes.box(person, "Harness%d" % side, Vector3(0.069, 0.51, 0.05),
				Vector3(side * 0.193, 1.14, 0.177), dark)
		ArtShapes.box(person, "ChestBand", Vector3(0.32, 0.046, 0.015), Vector3(0, 1.135, 0.23), accent)
	elif look == Look.NEIGHBOUR or look == Look.COMMUTER:
		_facet(person, "Scarf", Vector3(0.46, 0.157, 0.44), Vector3(0, 1.339, 0.015), accent)
		var scarf_tail := _facet(person, "ScarfTail", Vector3(0.153, 0.34, 0.068),
			Vector3(0.098, 1.17, 0.206), accent)
		scarf_tail.rotation.z = 0.29
		if look == Look.NEIGHBOUR:
			for i: int in 2:
				ArtShapes.box(person, "BagStrap%d" % i, Vector3(0.040, 0.43, 0.019),
					Vector3(-0.197 + i * 0.052, 1.12, 0.193), ArtShapes.material(Color("#c49d72")))
			_facet(person, "Shopper", Vector3(0.29, 0.37, 0.21), Vector3(-0.39, 0.76, 0.07),
				ArtShapes.material(Color("#a38165")))


static func _build_head(head: Node3D, look: int, face: Vector3, skin: Material, hair: Material, dark: Material) -> void:
	var chin: float = 0.33 if look in [Look.HOODIE, Look.CRISPY, Look.COMMUTER] else 0.43
	_shell(head, "Face", Vector3(0, 0.072, 0.095), [
		Vector3(-0.43 * face.y, 0.21 * face.x, 0.26 * face.z),
		Vector3(-0.38 * face.y, chin * face.x, 0.36 * face.z),
		Vector3(-0.26 * face.y, 0.47 * face.x, 0.47 * face.z),
		Vector3(0.10 * face.y, face.x * 0.50, 0.50 * face.z),
		Vector3(0.36 * face.y, face.x * 0.44, 0.44 * face.z),
		Vector3(0.46 * face.y, face.x * 0.27, 0.29 * face.z)], skin)
	var front: float = 0.095 + 0.49 * face.z
	var eye_y: float = 0.079 + 0.12 * face.y
	var eyelid := ArtShapes.material(Color("#dbc1af"))
	var brow_y: float = eye_y + 0.045
	for side: int in [-1, 1]:
		var x: float = 0.24 * side * face.x
		_facet(head, "Ear%d" % side, Vector3(0.052, 0.094, 0.057),
			Vector3(side * face.x * 0.478, eye_y - 0.03, 0.093), skin)
		var outer := _facet(head, "Eye%d" % side, Vector3(0.052, 0.022, 0.020),
			Vector3(x, eye_y, front - 0.011), eyelid)
		outer.rotation.y = 0.25 * side
		var pupil := _facet(head, "Pupil%d" % side, Vector3(0.019, 0.021, 0.012),
			Vector3(x - 0.005, eye_y, front - 0.003), dark)
		pupil.rotation.y = outer.rotation.y
		var brow := _facet(head, "Brow%d" % side, Vector3(0.062, 0.021, 0.012),
			Vector3(x, brow_y, front - 0.017), hair)
		brow.rotation.z = 0.14 * side if look in [Look.NEIGHBOUR, Look.COURIER] else -0.14 * side
	var bridge := _facet(head, "NoseBridge", Vector3(0.036, 0.084, 0.043),
		Vector3(0, eye_y - 0.026, front - 0.001), skin)
	bridge.rotation.x = -0.24
	_facet(head, "Nose", Vector3(0.048, 0.041, 0.043), Vector3(0, eye_y - 0.060, front + 0.003), skin)
	if look in [Look.BEANIE, Look.WORKER]:
		_shell(head, "Beard", Vector3(0, -0.021, 0.144), [
			Vector3(-0.11, 0.095, 0.102), Vector3(-0.058, 0.137, 0.144),
			Vector3(0.036, 0.145, 0.129)], hair)
	var smile := _facet(head, "Mouth", Vector3(0.081, 0.014, 0.018),
		Vector3(0.006, eye_y - 0.141, front + 0.001), ArtShapes.material(Color("#754641")))
	smile.rotation.z = 0.15 if look in [Look.COURIER, Look.CRISPY] else 0.03
	if look == Look.NEIGHBOUR:
		var rim := ArtShapes.material(Color("#574047"), 0.30)
		for side: int in [-1, 1]:
			var lens := _facet(head, "Spectacles%d" % side, Vector3(0.112, 0.082, 0.017),
				Vector3(0.085 * side, eye_y, front + 0.007), rim)
			lens.rotation.y = 0.12 * side
			_facet(head, "Lens%d" % side, Vector3(0.090, 0.063, 0.014),
				Vector3(0.085 * side, eye_y, front + 0.011), skin)
			ArtShapes.box(head, "GlassesEye%d" % side, Vector3(0.020, 0.026, 0.008),
				Vector3(0.081 * side, eye_y, front + 0.019), dark)
		ArtShapes.box(head, "Bridge", Vector3(0.073, 0.013, 0.009), Vector3(0, eye_y + 0.013, front + 0.018), rim)


static func _add_headwear(head: Node3D, hat: int, face: Vector3, coat: Material, accent: Material, hair: Material, dark: Material) -> void:
	match hat:
		Hat.HOOD, Hat.SCARF:
			var outer: Material = accent if hat == Hat.SCARF else coat
			_shell(head, "Hood", Vector3(0, 0.086, -0.081), [
				Vector3(-0.204, 0.188, 0.178), Vector3(-0.11, 0.205, 0.182), Vector3(0.106, 0.214, 0.191),
				Vector3(0.221, 0.192, 0.188), Vector3(0.274, 0.098, 0.153)], outer)
			# Keep the hood behind the features. Temple patches give the opening its silhouette.
			for side: int in [-1, 1]:
				var fold := _facet(head, "HoodFold%d" % side, Vector3(0.105, 0.340, 0.142),
					Vector3(side * 0.173, 0.066, 0.080), outer)
				fold.rotation.z = side * 0.20
			_add_fringe(head, face, hair)
		Hat.HELMET:
			var shell := ArtShapes.material(Color("#9da9af"), 0.17)
			_shell(head, "Helmet", Vector3(0, 0, 0.06), [
				Vector3(0.176, 0.230, 0.227), Vector3(0.247, 0.220, 0.215),
				Vector3(0.314, 0.176, 0.158), Vector3(0.338, 0.077, 0.094)], shell)
			_facet(head, "HelmetPeak", Vector3(0.39, 0.056, 0.24), Vector3(0, 0.19, 0.246), dark)
			_facet(head, "HelmetStripe", Vector3(0.40, 0.040, 0.44), Vector3(0, 0.204, 0.059), coat)
			for side: int in [-1, 1]:
				_facet(head, "HelmetStrap%d" % side, Vector3(0.035, 0.25, 0.045), Vector3(side * 0.148, 0.057, 0.186), dark)
		Hat.KNIT:
			_facet(head, "Beanie", Vector3(0.439, 0.27, 0.389), Vector3(0, 0.20, 0.068), dark)
			ArtShapes.cylinder(head, "RibbedCuff", 0.209, 0.089, Vector3(0, 0.176, 0.068), coat, 12).scale.z = 0.90
			ArtShapes.box(head, "KnitPatch", Vector3(0.079, 0.050, 0.012), Vector3(-0.047, 0.176, 0.257), accent)
		Hat.CAP:
			_facet(head, "WorkCap", Vector3(0.428, 0.203, 0.396), Vector3(0, 0.219, 0.087), coat)
			_facet(head, "CapBrim", Vector3(0.38, 0.049, 0.278), Vector3(0.028, 0.183, 0.219), accent)
		Hat.HAIR:
			_facet(head, "Hair", Vector3(0.42, 0.28, 0.383), Vector3(0, 0.196, 0.071), hair)
			for side: int in [-1, 1]:
				_facet(head, "Bob%d" % side, Vector3(0.16, 0.33, 0.287), Vector3(side * 0.149, 0.075, 0.020), hair)
			_add_fringe(head, face, hair)


static func _add_fringe(head: Node3D, face: Vector3, hair: Material) -> void:
	for i: int in 3:
		var lock := _facet(head, "Fringe%d" % i, Vector3(0.14, 0.064 - 0.007 * i, 0.060),
			Vector3(-0.10 + 0.078 * i, 0.221 + 0.008 * i, 0.078 + face.z * 0.50), hair)
		lock.rotation.z = -0.31 + 0.12 * i


static func _joint(parent: Node3D, name: String, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.name = name
	joint.position = at
	parent.add_child(joint)
	return joint


static func _facet(parent: Node3D, name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 7
	var shape := _mesh(parent, name, mesh, at, material)
	shape.scale = size
	return shape


# Each ring stores the height and the two radii of a cross-section.
static func _shell(parent: Node3D, name: String, at: Vector3, rings: Array[Vector3], material: Material) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	const SIDES: int = 16
	for ring: int in range(rings.size() - 1):
		for side: int in SIDES:
			var a: Vector3 = _rim(rings[ring], side, SIDES)
			var b: Vector3 = _rim(rings[ring], side + 1, SIDES)
			var c: Vector3 = _rim(rings[ring + 1], side, SIDES)
			var d: Vector3 = _rim(rings[ring + 1], side + 1, SIDES)
			for point: Vector3 in [a, c, b, b, c, d]:
				surface.add_vertex(point)
	for side: int in SIDES:
		for point: Vector3 in [Vector3.UP * rings[0].x, _rim(rings[0], side, SIDES), _rim(rings[0], side + 1, SIDES),
			Vector3.UP * rings[-1].x, _rim(rings[-1], side + 1, SIDES), _rim(rings[-1], side, SIDES)]:
			surface.add_vertex(point)
	surface.generate_normals()
	return _mesh(parent, name, surface.commit(), at, material)


static func _rim(ring: Vector3, side: int, segments: int) -> Vector3:
	var angle: float = TAU * (side + 0.5) / segments
	return Vector3(sin(angle) * ring.y, ring.x, cos(angle) * ring.z)


static func _mesh(parent: Node3D, name: String, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance
