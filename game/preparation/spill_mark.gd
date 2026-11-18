class_name SpillMark
extends MeshInstance3D

signal settled

# Each mesh has a clipped footprint in support-local coordinates.
const GRAVITY: float = 9.81
var _landing: Vector3
var _launch_offset: Vector3
var _flight: float
var _rebound: float
var _spread: float
var _elapsed: float
var _resting_scale: Vector3


func launch(landing: Vector3, launch_offset: Vector3, drop: float, restitution: float, spread: float,
		resting_scale: Vector3 = Vector3.ONE) -> void:
	_landing = landing
	_launch_offset = launch_offset
	_flight = sqrt(2.0 * drop / GRAVITY)
	_rebound = 2.0 * _flight * restitution
	_spread = spread
	_elapsed = 0.0
	_resting_scale = resting_scale
	scale = resting_scale
	_physics_process(0.0)
	set_physics_process(true)


func launch_liquid(landing: Vector3, launch_offset: Vector3, rng: RandomNumberGenerator,
		resting_scale: Vector3 = Vector3.ONE) -> void:
	launch(landing, launch_offset, rng.randf_range(0.16, 0.26), 0.0, rng.randf_range(0.18, 0.31), resting_scale)


func retarget(landing: Vector3) -> void:
	_landing = landing


static func liquid_contour(center: Vector2, radius: Vector2, angle: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array()
	var phase: float = rng.randf_range(0.0, TAU)
	var lobes: float = rng.randi_range(3, 5)
	for index: int in range(24):
		var t: float = TAU * index / 24.0
		var edge: float = 1.0 + sin(t * lobes + phase) * 0.21 + cos(t * 2.0 - phase) * 0.12
		points.append(center + (Vector2.from_angle(t) * radius * edge).rotated(angle))
	return points


static func liquid_stamp(seed_value: int, material: StandardMaterial3D) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var angle: float = rng.randf_range(-PI, PI)
	var shapes: Array[PackedVector2Array] = [liquid_contour(Vector2.ZERO, Vector2(0.38, 0.28), angle, rng)]
	for index: int in range(2):
		var center: Vector2 = Vector2.from_angle(angle + index * 2.4) * rng.randf_range(0.39, 0.44)
		shapes.append(liquid_contour(center, Vector2(0.055, 0.043), angle, rng))
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	for contour: PackedVector2Array in shapes:
		for index: int in Geometry2D.triangulate_polygon(contour):
			var point: Vector2 = contour[index]
			builder.set_normal(Vector3.UP)
			builder.add_vertex(Vector3(point.x, 0.5, point.y))
	return builder.commit()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var air: float = maxf(0.0, 0.5 * GRAVITY * (_flight * _flight - _elapsed * _elapsed))
	var contact_time: float = maxf(0.0, _elapsed - _flight)
	if _elapsed >= _flight and contact_time < _rebound:
		air = 0.5 * GRAVITY * contact_time * (_rebound - contact_time)
	var drift: float = 1.0 - minf(_elapsed / _flight, 1.0)
	position = _landing + Vector3.UP * air + _launch_offset * drift
	if _spread > 0.0:
		var wet: float = 1.0 - pow(1.0 - minf(contact_time / _spread, 1.0), 2.0)
		var width: float = lerpf(0.38, 1.0, wet)
		scale = _resting_scale * Vector3(width, 1.0, width)
	if contact_time >= maxf(_rebound, _spread) and _elapsed >= _flight:
		set_physics_process(false)
		settled.emit()
