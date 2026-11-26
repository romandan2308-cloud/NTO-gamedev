class_name GrillArt
extends Node3D

var _selectors: Array[Node3D] = []
var _lamps: Array[StandardMaterial3D] = []


func _ready() -> void:
	var steel := ShaderMaterial.new()
	steel.shader = preload("res://assets/materials/steel.gdshader")
	var graphite := ArtShapes.material(Color("#242729"), 0.45, 0.69)
	var trim := ArtShapes.material(Color("#313a40"), 0.72, 0.46)
	var ivory := ArtShapes.material(Color("#f0c596"), 0.0, 0.72)
	ArtShapes.box(self, "Edge", Vector3(1.91, 0.047, 1.24), Vector3(0, 0.158, 0), steel)
	ArtShapes.box(self, "ControlPanel", Vector3(1.87, 0.235, 0.070), Vector3(0, -0.024, 0.646), trim)
	ArtShapes.box(self, "LowerLip", Vector3(1.91, 0.035, 0.075), Vector3(0, -0.148, 0.656), steel)
	ArtShapes.box(self, "DripTrayHandle", Vector3(0.19, 0.028, 0.047), Vector3(0, -0.113, 0.698), steel)
	for side: int in [-1, 1]:
		var center: float = side * 0.463
		ArtShapes.box(self, "PlateRim", Vector3(0.89, 0.052, 1.13), Vector3(center, 0.187, -0.014), graphite)
		for vent: int in 5:
			ArtShapes.box(self, "Vent", Vector3(0.014, 0.075, 0.009),
				Vector3(side * 0.921 + side * 0.008 - side * 0.039 * vent, -0.026, 0.684), graphite)
		_front_disc("Bezel", 0.092, 0.028, Vector3(center, -0.005, 0.683), steel)
		var knob := Node3D.new()
		knob.name = "Selector%d" % (_selectors.size() + 1)
		knob.position = Vector3(center, -0.005, 0.691)
		add_child(knob)
		_selectors.append(knob)
		ArtShapes.cylinder(knob, "Body", 0.074, 0.068, Vector3(0, 0, 0.033), graphite, 24).rotation.x = PI / 2.0
		for rib: int in 16:
			var angle: float = TAU * rib / 16.0
			var grip := ArtShapes.box(knob, "Grip", Vector3(0.013, 0.017, 0.046),
				Vector3(0.072 * sin(angle), 0.072 * cos(angle), 0.033), graphite)
			grip.rotation.z = -angle
		ArtShapes.box(knob, "Pointer", Vector3(0.013, 0.055, 0.008), Vector3(0, 0.024, 0.070), ivory)
		for tick: float in [-0.98, 0.98]:
			var mark := ArtShapes.box(self, "ModeMark", Vector3(0.013, 0.025, 0.007),
				Vector3(center + sin(tick) * 0.101, cos(tick) * 0.094, 0.687), ivory)
			mark.rotation.z = -tick
		var lamp := ArtShapes.material(Color("#594139"), 0.18, 0.44)
		_front_disc("PilotLight", 0.022, 0.013, Vector3(center + 0.13, -0.005, 0.689), lamp)
		_lamps.append(lamp)
		update_channel(_selectors.size() - 1, side > 0, false)


func update_channel(index: int, crispy: bool, heating: bool) -> void:
	_selectors[index].rotation.z = -0.98 if crispy else 0.98
	var bulb: StandardMaterial3D = _lamps[index]
	if bulb.emission_enabled == heating:
		return
	bulb.emission_enabled = heating
	bulb.emission = Color("#ff8e3d")
	bulb.emission_energy_multiplier = 0.8
	bulb.albedo_color = Color("#f29149") if heating else Color("#594139")


func _front_disc(id: String, radius: float, depth: float, at: Vector3, material: Material) -> void:
	ArtShapes.cylinder(self, id, radius, depth, at, material, 28).rotation.x = PI / 2.0
