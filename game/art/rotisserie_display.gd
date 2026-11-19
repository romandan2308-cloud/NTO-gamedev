extends Node3D

const LEVELS: int = 18
const SIDES: int = 18
const TURN_SPEED: float = 0.56

var _spits: Array[Node3D] = []


func _ready() -> void:
	var steel := ArtShapes.material(Color(0.37, 0.40, 0.42), 0.65, 0.32)
	var dark := ArtShapes.material(Color(0.10, 0.09, 0.085), 0.3, 0.65)
	var heater := ArtShapes.material(Color(0.61, 0.16, 0.045))
	heater.emission_enabled = true
	heater.emission = Color(0.95, 0.26, 0.06)
	heater.emission_energy_multiplier = 0.55
	ArtShapes.box(self, "Stand", Vector3(0.75, 1.01, 0.65), Vector3(0, -0.51, 0), dark)
	ArtShapes.box(self, "DripTray", Vector3(0.75, 0.10, 0.64), Vector3(0, 0.05, 0), steel)
	ArtShapes.box(self, "Back", Vector3(0.75, 1.22, 0.06), Vector3(0, 0.70, -0.25), dark)
	ArtShapes.box(self, "Top", Vector3(0.75, 0.09, 0.52), Vector3(0, 1.32, -0.05), steel)
	for side: float in [-1.0, 1.0]:
		ArtShapes.box(self, "Upright", Vector3(0.036, 1.22, 0.051), Vector3(side * 0.35, 0.70, -0.19), steel)
		for index: int in range(3):
			ArtShapes.box(self, "HeatingElement", Vector3(0.091, 0.27, 0.025),
				Vector3(side * 0.18, 0.35 + 0.31 * index, -0.207), heater)
		var spit := Node3D.new()
		spit.name = "Spit1" if side < 0.0 else "Spit2"
		spit.position = Vector3(side * 0.179, 0.69, 0.052)
		spit.rotation.y = side * 0.8
		add_child(spit)
		_spits.append(spit)
		ArtShapes.cylinder(spit, "Skewer", 0.018, 1.22, Vector3.ZERO, steel)
		var meat := MeshInstance3D.new()
		meat.name = "Meat"
		meat.mesh = _meat_stack(side > 0.0)
		spit.add_child(meat)


func _process(delta: float) -> void:
	for index: int in range(_spits.size()):
		_spits[index].rotate_y(delta * (TURN_SPEED - 0.12 * index))


func _meat_stack(darker: bool) -> ArrayMesh:
	var material := ArtShapes.material(Color.WHITE, 0.0, 0.74)
	material.vertex_color_use_as_albedo = true
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	var height: float = 1.0 if darker else 0.92
	var pale := Color(0.53, 0.26, 0.11) if darker else Color(0.81, 0.49, 0.24)
	var crust := Color(0.17, 0.06, 0.027) if darker else Color(0.32, 0.12, 0.046)
	for level: int in range(LEVELS):
		for sector: int in range(SIDES):
			var lower := Vector2i(level, sector)
			var lower_next := Vector2i(level, sector + 1)
			var upper := Vector2i(level + 1, sector)
			var upper_next := Vector2i(level + 1, sector + 1)
			for vertex: Vector2i in [lower, lower_next, upper, lower_next, upper_next, upper]:
				var t: float = float(vertex.x) / LEVELS
				var angle: float = TAU * (vertex.y % SIDES) / SIDES
				var taper: float = smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(0.84, 1.0, t))
				var layer: float = cos(vertex.x * 2.45 + sin(angle * 2.0) * 0.75)
				var profile: float = 0.96 + 0.08 * cos(angle * 3.0 + t * 5.0) + 0.06 * layer
				var radius: float = 0.008 + 0.155 * taper * lerpf(0.49, 1.16, t) * profile
				var toasted: float = clampf(0.48 + 0.25 * cos(angle * 2.0 - 0.6) + 0.25 * layer, 0.0, 1.0)
				builder.set_color(pale.lerp(crust, toasted))
				builder.add_vertex(Vector3(cos(angle) * radius, (t - 0.5) * height, sin(angle) * radius))
	builder.generate_normals()
	return builder.commit()
