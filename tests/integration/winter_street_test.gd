extends SceneTree

const SHIFT_SCENE: PackedScene = preload("res://game/shift/shift.tscn")

var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_packed(SHIFT_SCENE)
	await scene_changed
	var shift := current_scene as ShiftController
	shift.set_process(false)
	var street: Node3D = shift.get_node("World/Kitchen/WinterStreet")
	var trees := street.get_node("WinterTrees")
	var spruce: MeshInstance3D = trees.get_node("Spruce3")
	var ash: MeshInstance3D = trees.get_node("Ash4")
	_expect(trees.get_child_count() == 12 and spruce.mesh.get_surface_count() == 2 and ash.mesh.get_surface_count() == 1,
		"На улице должны быть заснеженные ели и голые лиственные деревья")
	for tree: MeshInstance3D in trees.get_children():
		var bounds: AABB = tree.transform * tree.get_aabb()
		_expect(tree.layers == 2 and bounds.position.y < -0.22 and bounds.end.y > 3.0,
			"Дерево %s не на снегу или не освещено как уличный объект" % tree.name)
	var traffic: Node3D = street.get_node("Traffic")
	traffic.set_process(false)
	var bus: Node3D = traffic.get_node("Bus")
	var stop: Marker3D = traffic.get_node("BusStop")
	var east: Node3D = traffic.get_node("Eastbound/EastCamry")
	var west: Node3D = traffic.get_node("Westbound/Golf")
	var polo: Node3D = traffic.get_node("Eastbound/Polo")
	var west_camry: Node3D = traffic.get_node("Westbound/WestCamry")
	for vehicle: Node3D in [east, west, polo, west_camry, bus]:
		_expect(vehicle.find_children("Wheel*", "MeshInstance3D", true, false).size() == 4,
			"У %s нет четырёх отдельных колёс" % vehicle.name)
	var east_wheel := _first_wheel(east)
	var west_wheel := _first_wheel(west)
	var bus_wheel := _first_wheel(bus)
	var lamp: Node3D = street.get_node("StreetLamps/Lamp5")
	var light: SpotLight3D = lamp.get_node("StreetLight")
	var lamp_mesh := lamp.get_node("GalvanizedPole").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_expect(lamp_mesh.get_aabb().size.z > 2.5 and light.position.z < -2.0 and light.light_cull_mask == 2,
		"Кронштейн фонаря или свет не вынесен над проезжей частью")
	var initial_east: Vector3 = east.global_position
	var initial_west: Vector3 = west.global_position
	_expect(not bus.visible and street.get_node("PanelHouses").get_child_count() >= 2, "Дома не собраны или автобус появился до начала рейса")
	traffic._process(1.0)
	_expect(east.global_position.x > initial_east.x and west.global_position.x < initial_west.x, "Машины не движутся в противоположных направлениях")
	_expect(is_equal_approx(east.global_position.z, initial_east.z) and is_equal_approx(west.global_position.z, initial_west.z), "Машины съехали с полос")
	_expect(_roll_matches(east_wheel, east.global_position.x - initial_east.x)
		and _roll_matches(west_wheel, initial_west.x - west.global_position.x),
		"Колёса должны вращаться по пройденному расстоянию в обоих направлениях")
	traffic._process(4.0)
	var approach_x: float = bus.position.x
	_expect(bus.visible and approach_x < stop.position.x - 10.0, "Автобус не появился на подъезде")
	traffic._process(4.0)
	_expect(bus.visible and bus.position.is_equal_approx(stop.position), "Автобус не остановился по маркеру напротив окна")
	var east_at_stop: float = east.global_position.x
	var bus_angle_at_stop: float = bus_wheel.rotation.x
	_expect(_roll_matches(bus_wheel, bus.position.x + 35.0), "Колёса автобуса не следуют за торможением")
	traffic._process(3.0)
	_expect(bus.position.is_equal_approx(stop.position) and east.global_position.x != east_at_stop, "Остановка автобуса заморозила движение")
	_expect(is_equal_approx(bus_wheel.rotation.x, bus_angle_at_stop), "Колёса автобуса движутся на остановке")
	traffic._process(3.5)
	_expect(bus.visible and bus.position.x > stop.position.x and is_equal_approx(bus.position.z, stop.position.z), "Автобус не выехал с остановки")
	_expect(not is_equal_approx(bus_wheel.rotation.x, bus_angle_at_stop)
		and _roll_matches(bus_wheel, bus.position.x + 35.0), "Колёса автобуса не возобновили вращение при отъезде")
	_expect(_roll_matches(east_wheel, 15.5 * traffic.traffic_speed),
		"Перенос машины на начало полосы нарушил вращение колёс")
	traffic._process(10.0)
	_expect(not bus.visible, "Автобус остался на улице между рейсами")
	traffic._process(18.0)
	_expect(bus.visible and bus.position.is_equal_approx(stop.position), "Автобус не повторил рейс")
	var camera: Camera3D = shift._camera_rig.camera
	var passenger_window: Vector3 = stop.global_position + Vector3.UP * 1.65
	var ray: Vector3 = passenger_window - camera.global_position
	var window: MeshInstance3D = shift.get_node("World/Kitchen/Room/Window")
	var glass_hit: Vector3 = camera.global_position + ray * ((window.global_position.z - camera.global_position.z) / ray.z)
	var glass_bounds: AABB = window.global_transform * window.get_aabb()
	_expect(glass_bounds.grow(0.01).has_point(glass_hit) and root.get_visible_rect().has_point(camera.unproject_position(passenger_window)),
		"Автобусная остановка не видна через окно общего ракурса")
	var flakes: CPUParticles3D = street.get_node("SnowNearWindow")
	_expect(flakes.emitting and flakes.position.z + flakes.emission_box_extents.z < window.global_position.z,
		"Снег не идёт или частицы рождаются внутри кухни")
	traffic.set_process(true)
	shift.session.start_shift()
	var lamp_energy := light.light_energy
	var beam: SpotLight3D = east.get_node("RunningLights/LowBeam")
	var sun: DirectionalLight3D = street.get_node("Moonlight")
	var dawn_energy := sun.light_energy
	var clock := shift.wall_clock
	_expect(is_equal_approx(ShiftWallClock.OPEN_HOUR, 8.0) and lamp_energy > 0.0 and beam.is_visible_in_tree(), "В 08:00 фонари и фары должны гореть")
	shift.session.pause()
	_expect(not traffic.can_process(), "Движение улицы не останавливается с паузой игры")
	shift.session.advance(300.0)
	_expect(is_zero_approx(clock.progress) and is_equal_approx(sun.light_energy, dawn_energy), "Освещение изменилось на паузе")
	shift.session.resume()
	_expect(traffic.can_process(), "Движение улицы не возобновляется")
	shift.session.advance(shift.session.duration_seconds * 0.5)
	_expect(is_equal_approx(clock.progress, 0.5) and is_zero_approx(angle_difference(clock._hour.rotation.z, -TAU * 15.0 / 12.0)), "Стрелки не показывают 15:00 в середине смены")
	_expect(sun.light_energy > dawn_energy and not light.visible and not beam.is_visible_in_tree(), "Днём улица не посветлела или фары остались включёнными")
	shift.session.advance(shift.session.duration_seconds * 0.5)
	_expect(is_equal_approx(clock.progress, 1.0) and is_zero_approx(angle_difference(clock._hour.rotation.z, -TAU * 22.0 / 12.0)), "Стрелки не показывают 22:00 при закрытии")
	_expect(is_equal_approx(sun.light_energy, dawn_energy) and is_equal_approx(light.light_energy, lamp_energy) and beam.is_visible_in_tree(), "В конце смены не вернулось ночное освещение")
	if _failures == 0:
		print("PASS: зимняя улица, снег и рейс автобуса")
	await AudioTestCleanup.finish(self, int(_failures > 0))


func _first_wheel(vehicle: Node3D) -> MeshInstance3D:
	return vehicle.find_children("WheelFrontLeft", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _roll_matches(wheel: MeshInstance3D, distance: float) -> bool:
	var radius: float = wheel.get_aabb().size.y * 0.5
	return is_zero_approx(angle_difference(wheel.rotation.x, fposmod(distance / radius, TAU)))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
