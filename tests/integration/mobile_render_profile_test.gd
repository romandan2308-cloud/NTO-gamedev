extends SceneTree

const SHIFT_SCENE: PackedScene = preload("res://game/shift/shift.tscn")
const MobileProfile := preload("res://game/settings/mobile_render_profile.gd")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(MobileProfile.enabled(), "Mobile profile must be enabled by --mobile-profile")
	change_scene_to_packed(SHIFT_SCENE)
	await scene_changed
	var shift := current_scene as ShiftController
	shift.set_process(false)
	var street: Node3D = shift.get_node("World/Kitchen/WinterStreet")
	var amounts: Dictionary = {"SnowNearWindow": 120, "SnowOverRoad": 150, "SnowByHouses": 60}
	for path: String in amounts:
		var particles := street.get_node(path) as CPUParticles3D
		_expect(particles.amount == amounts[path] and particles.fixed_fps == 30 and particles.emitting,
			"Snow layer %s must retain reduced animation" % path)
	var traffic: Node3D = street.get_node("Traffic")
	for path: String in ["Eastbound/EastCamry", "Eastbound/Polo", "Westbound/Golf", "Westbound/WestCamry", "Bus"]:
		var vehicle: Node3D = traffic.get_node(path)
		var rig := vehicle.get_node_or_null("RunningLights") as Node3D
		_expect(rig != null, "Vehicle must retain visible lamp decoration: %s" % path)
		if rig != null:
			_expect(rig.get_child_count() > 0 and not rig.has_node("LowBeam") and not rig.has_node("LowBeamOnRoad"),
				"Decorative vehicle must not create real-time headlight or road reflection: %s" % path)
	_expect(not shift.has_node("KitchenHoverOutline"), "Mobile profile must not allocate the hover viewport")
	_expect(shift.interaction != null and shift.session != null and shift.fulfillment != null,
		"Mobile profile must preserve the main interaction and shift systems")
	_expect(is_equal_approx(shift.session.duration_seconds, 600.0), "Graphics profile must not change shift duration")
	if _failures == 0:
		print("PASS: mobile rendering profile")
	await AudioTestCleanup.finish(self, int(_failures > 0))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
