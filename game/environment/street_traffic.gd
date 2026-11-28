extends Node3D
## Traffic shares the authored lanes with a separate bus bay at the window.

@export var traffic_speed: float = 6.8
@export var bus_speed: float = 7.2
@export var bus_stop_seconds: float = 4.5
@export var bus_interval_seconds: float = 33.0

const ROAD_END: float = 35.0
const BRAKING_DISTANCE: float = 7.0
const FIRST_BUS_DELAY: float = 2.5

var _lighting := preload("res://game/environment/vehicle_lights.gd").new()
var _elapsed: float = 0.0
var _cars: Array[Node3D] = []
var _car_start: Array[float] = []
var _car_speed: Array[float] = []
var _wheels: Dictionary[Node3D, Dictionary] = {}

@onready var _bus: Node3D = $Bus
@onready var _stop: Marker3D = $BusStop


func _ready() -> void:
	_add_lane($Eastbound, traffic_speed)
	_add_lane($Westbound, -traffic_speed * 1.13)
	_register_wheels(_bus)
	_lighting.attach(_bus)
	_bus.position = _stop.position
	_update_bus()


func _add_lane(lane: Node3D, speed: float) -> void:
	for car: Node3D in lane.get_children():
		_cars.append(car)
		_car_start.append(car.position.x)
		_car_speed.append(speed)
		_register_wheels(car)
		_lighting.attach(car)


func set_night_lighting(strength: float) -> void:
	_lighting.set_intensity(strength)


func _register_wheels(vehicle: Node3D) -> void:
	var radii: Dictionary[MeshInstance3D, float] = {}
	for wheel: MeshInstance3D in vehicle.find_children("Wheel*", "MeshInstance3D", true, false):
		var radius := wheel.get_aabb().size.y * 0.5
		if radius > 0.0:
			radii[wheel] = radius
	_wheels[vehicle] = radii


func _roll_wheels(vehicle: Node3D, distance: float) -> void:
	var radii: Dictionary[MeshInstance3D, float] = _wheels[vehicle]
	for wheel: MeshInstance3D in radii:
		wheel.rotation.x = fposmod(distance / radii[wheel], TAU)


func _process(delta: float) -> void:
	_elapsed += delta
	for index: int in _cars.size():
		var car: Node3D = _cars[index]
		var travel: float = _elapsed * _car_speed[index]
		car.position.x = wrapf(_car_start[index] + travel, -ROAD_END, ROAD_END)
		# Measure from the unwrapped path so cycling a lane does not jump the wheels.
		_roll_wheels(car, absf(travel))
	_update_bus()
	if _bus.visible:
		_roll_wheels(_bus, _bus.position.x + ROAD_END)


func _update_bus() -> void:
	var stop_x: float = _stop.position.x
	var braking_time: float = 2.0 * BRAKING_DISTANCE / bus_speed
	var approach_time: float = (stop_x + ROAD_END - BRAKING_DISTANCE) / bus_speed
	var travel_time: float = 2.0 * braking_time + bus_stop_seconds + (2.0 * ROAD_END - 2.0 * BRAKING_DISTANCE) / bus_speed
	var time: float = fposmod(_elapsed - FIRST_BUS_DELAY, maxf(bus_interval_seconds, travel_time + 1.0))
	_bus.visible = _elapsed >= FIRST_BUS_DELAY and time < travel_time
	if not _bus.visible:
		return
	if time < approach_time:
		_bus.position.x = -ROAD_END + time * bus_speed
		return
	time -= approach_time
	if time < braking_time:
		var remaining: float = 1.0 - time / braking_time
		_bus.position.x = stop_x - BRAKING_DISTANCE * remaining * remaining
		return
	time -= braking_time
	if time < bus_stop_seconds:
		_bus.position.x = stop_x
		return
	time -= bus_stop_seconds
	if time < braking_time:
		var progress: float = time / braking_time
		_bus.position.x = stop_x + BRAKING_DISTANCE * progress * progress
		return
	_bus.position.x = stop_x + BRAKING_DISTANCE + (time - braking_time) * bus_speed
