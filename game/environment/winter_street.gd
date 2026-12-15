@tool
class_name WinterStreet
extends Node3D

const NIGHT_BLUE := Color("#738dbf")
const LOW_SUN := Color("#ffbb80")
const DAY_SUN := Color("#fff0d7")
const LAMP_COLOR := Color("#ffcc8a")

const Glow := preload("res://game/environment/street_glow.gd")
const MobileProfile := preload("res://game/settings/mobile_render_profile.gd")

var _lamp_glow := Glow.material(LAMP_COLOR)
var _window_glass: ShaderMaterial
var _sky: ProceduralSkyMaterial
var _environment: Environment
var _lamps: Array[SpotLight3D] = []
var _lens: StandardMaterial3D
var _last_minute := -1
@onready var _sun: DirectionalLight3D = $Moonlight


func _ready() -> void:
	for child: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		child.layers = 2
	if Engine.is_editor_hint():
		return
	if MobileProfile.enabled():
		_apply_mobile_snow()
	_window_glass = preload("res://game/environment/apartment_windows.gd").install($PanelHouses)
	for pole: Node3D in $StreetLamps.get_children():
		var light: SpotLight3D = pole.get_node("StreetLight")
		light.light_color = LAMP_COLOR
		_lamps.append(light)
		Glow.add(pole, light.position + Vector3.DOWN * 0.05, 1.52, _lamp_glow)
		for body: MeshInstance3D in pole.find_children("*", "MeshInstance3D", true, false):
			for i: int in body.mesh.get_surface_count():
				var surface := body.mesh.surface_get_material(i) as StandardMaterial3D
				if surface != null and surface.emission_enabled:
					if _lens == null:
						_lens = surface.duplicate() as StandardMaterial3D
						_lens.emission = LAMP_COLOR
					body.set_surface_override_material(i, _lens)


func _apply_mobile_snow() -> void:
	# Keep all three snow layers, but reduce CPU simulation and transparent overdraw.
	var near: CPUParticles3D = $SnowNearWindow
	var road: CPUParticles3D = $SnowOverRoad
	var houses: CPUParticles3D = $SnowByHouses
	near.amount = 120
	road.amount = 150
	houses.amount = 60
	for particles: CPUParticles3D in [near, road, houses]:
		particles.fixed_fps = 30


func configure_sky(world: WorldEnvironment) -> void:
	_environment = world.environment.duplicate() as Environment
	world.environment = _environment
	_sky = ProceduralSkyMaterial.new()
	_sky.sun_angle_max = 0.0
	_sky.sky_curve = 0.36
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.sky_material = _sky
	_environment.sky = sky
	_environment.background_mode = Environment.BG_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	set_hour(ShiftWallClock.OPEN_HOUR)


func set_hour(hour: float) -> void:
	var minute := roundi(hour * 60.0)
	if minute == _last_minute:
		return
	_last_minute = minute
	var day := smoothstep(8.12, 11.1, hour) * (1.0 - smoothstep(16.0, 20.4, hour))
	var twilight := 4.0 * day * (1.0 - day)
	var sky_color := NIGHT_BLUE.lerp(DAY_SUN, day).lerp(LOW_SUN, twilight * 0.72)
	_sun.light_color = sky_color
	_sun.light_energy = lerpf(0.075, 1.05, day)
	_sun.rotation_degrees = Vector3(lerpf(-15.0, -53.0, day), lerpf(-65.0, 65.0, (hour - 8.0) / 14.0), 0.0)

	if _environment != null:
		_environment.ambient_light_energy = lerpf(0.16, 0.63, day)
		_environment.ambient_light_color = Color("#778eb7").lerp(Color("#e1eafa"), day)
		_sky.sky_top_color = Color("#0e1933").lerp(Color("#72a2d5"), day)
		_sky.sky_horizon_color = Color("#28364e").lerp(Color("#dfecf4"), day).lerp(Color("#e7a683"), twilight * 0.8)
		_sky.ground_horizon_color = _sky.sky_horizon_color
		_sky.ground_bottom_color = _sky.sky_horizon_color.darkened(0.45)

	var night := 1.0 - smoothstep(0.10, 0.72, day)
	for lamp: SpotLight3D in _lamps:
		lamp.visible = night > 0.001
		lamp.light_energy = 4.65 * night
	_lamp_glow.set_shader_parameter("intensity", night)
	_window_glass.set_shader_parameter("night", night)
	if _lens != null:
		_lens.emission_energy_multiplier = 2.6 * night
	$Traffic.set_night_lighting(night)
