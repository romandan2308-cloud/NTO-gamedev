extends RefCounted

const MOUNTS := {
	"toyota_camry_2020": [Vector3(0.70, 0.68, 2.29), Vector3(0.72, 0.81, -2.30)],
	"volkswagen_polo": [Vector3(0.63, 0.68, 2.03), Vector3(0.66, 0.78, -2.10)],
	"volkswagen_golf_gti": [Vector3(0.64, 0.66, 1.99), Vector3(0.64, 0.80, -2.03)],
	"laz_699": [Vector3(0.94, 0.93, 5.23), Vector3(1.09, 1.03, -5.17)],
}

const Glow := preload("res://game/environment/street_glow.gd")
const MobileProfile := preload("res://game/settings/mobile_render_profile.gd")
var _white_glow := Glow.material(Color("#fff0c9"))
var _red_glow := Glow.material(Color("#ff3723"))
var _reflections: Array[ShaderMaterial] = []
var _front := StandardMaterial3D.new()
var _rear := StandardMaterial3D.new()
var _lights: Array[SpotLight3D] = []
var _rigs: Array[Node3D] = []


func _init() -> void:
	for material: StandardMaterial3D in [_front, _rear]:
		material.emission_enabled = true
		material.roughness = 0.28
	_front.emission = Color("#fff0c8")
	_front.albedo_color = Color("#fff4de")
	_rear.emission = Color("#ff3524")
	_rear.albedo_color = Color("#da261a")


func attach(vehicle: Node3D) -> void:
	var model := vehicle.scene_file_path.get_file().get_basename()
	if not MOUNTS.has(model):
		return
	var rig := Node3D.new()
	rig.name = "RunningLights"
	vehicle.add_child(rig)
	_rigs.append(rig)
	var mounts: Array = MOUNTS[model]
	for end: int in mounts.size():
		var mount: Vector3 = mounts[end]
		for side: int in [-1, 1]:
			var lens := MeshInstance3D.new()
			var glass := SphereMesh.new()
			glass.radial_segments = 12
			glass.rings = 4
			glass.material = _front if end == 0 else _rear
			lens.mesh = glass
			lens.position = Vector3(mount.x * side, mount.y, mount.z)
			lens.scale = Vector3(0.24, 0.10, 0.10)
			if model == "laz_699":
				lens.scale = Vector3(0.18, 0.17, 0.12)
			lens.rotation.y = (0.48 if end == 0 else -0.48) * side
			lens.layers = 2
			lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rig.add_child(lens)
			var outward := Vector3(side * 0.04, 0, 0.048 if end == 0 else -0.048)
			Glow.add(rig, lens.position + outward, 0.83 if end == 0 else 0.48, _white_glow if end == 0 else _red_glow)
	# On mobile/web keep the emissive lenses and halos, not extra real-time lights
	# or transparent road-reflection meshes for each decorative vehicle.
	if MobileProfile.enabled():
		return
	var beam := SpotLight3D.new()
	beam.name = "LowBeam"
	var front: Vector3 = mounts[0]
	beam.position = Vector3(0, front.y, front.z + 0.10)
	beam.rotation = Vector3(-0.13, PI, 0.0)
	beam.light_color = _front.emission
	beam.light_cull_mask = 2
	beam.spot_range = 13.0
	beam.spot_angle = 28.0
	beam.spot_attenuation = 0.8
	beam.light_specular = 0.35
	rig.add_child(beam)
	_lights.append(beam)

	var reflection := ShaderMaterial.new()
	reflection.shader = preload("res://assets/materials/low_beam_on_snow.gdshader")
	reflection.set_shader_parameter("lamp_spacing", front.x)
	_reflections.append(reflection)
	var patch := PlaneMesh.new()
	patch.size = Vector2(6.0, 9.0)
	patch.material = reflection
	var pool := MeshInstance3D.new()
	pool.name = "LowBeamOnRoad"
	pool.mesh = patch
	pool.layers = 2
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.position = Vector3(0, 0.022, front.z + 4.5)
	rig.add_child(pool)


func set_intensity(strength: float) -> void:
	_white_glow.set_shader_parameter("intensity", strength)
	_red_glow.set_shader_parameter("intensity", strength)
	for material: ShaderMaterial in _reflections:
		material.set_shader_parameter("night", strength)
	for rig: Node3D in _rigs:
		rig.visible = strength > 0.001
	for beam: SpotLight3D in _lights:
		beam.light_energy = strength * 3.8
	_front.emission_energy_multiplier = strength * 3.0
	_rear.emission_energy_multiplier = strength * 1.8
