class_name FallingDishBody
extends RigidBody3D

signal filling_spilled(lost: Dictionary, source: Vector3, push: Vector3)

const RULES: FallRules = preload("res://data/balance/fall_rules.tres")
var order_id: StringName
var sequence: int
var impact_notifications: int = 0
var _flow: OrderFulfillmentService
var _open_sheet: bool
var _impact_queued: bool = false
var _previous_velocity: Vector3 = Vector3.ZERO


func configure(state: Dictionary, flow: OrderFulfillmentService, filling_top: float) -> void:
	_flow = flow
	order_id = state.order_id
	sequence = state.fall_sequence
	mass = RULES.mass
	collision_layer = 4
	collision_mask = 1
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = true
	var material := PhysicsMaterial.new()
	material.bounce = RULES.bounce
	material.friction = RULES.friction
	physics_material_override = material
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var rolled: bool = state.readiness != DishModel.Readiness.ASSEMBLING
	_open_sheet = not rolled
	var height: float = 0.34 if rolled else maxf(0.06, filling_top + 0.01)
	var size: Vector2 = PreparationService.LAVASH_SIZE
	box.size = Vector3(0.86, height, 0.34) if rolled else Vector3(size.x, height, size.y)
	if _open_sheet:
		material.bounce = 0.08
		var tilt: float = -1.0 if sequence % 2 == 0 else 1.0
		rotation = Vector3(tilt * 0.13, 0.0, -tilt * 0.11)
		angular_velocity = Vector3(tilt * 0.38, 0.0, -tilt * 0.27)
	collision.shape = box
	# Свёрнутый меш центрирован на 0,145, его нижняя кромка ниже origin.
	# Коллайдер охватывает изображение, а не оставляет кромку внутри стола.
	collision.position.y = 0.145 if rolled else height / 2.0 - 0.01
	add_child(collision)
	body_entered.connect(_contact)


func _contact(_body: Node) -> void:
	impact_notifications += 1


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _impact_queued:
		return
	if state.get_contact_count() == 0:
		_previous_velocity = state.linear_velocity
		return
	_impact_queued = true
	var edge := Vector2.ZERO
	var direction := Vector3.ZERO
	if _open_sheet:
		var to_sheet: Transform3D = state.transform.affine_inverse()
		# Several contacts on a level surface average out. A tipped sheet hits
		# first with an edge or corner and sends the pieces in that direction.
		for index: int in state.get_contact_count():
			var point: Vector3 = to_sheet * state.get_contact_local_position(index)
			edge += Vector2(point.x, point.z)
		edge = (edge / PreparationService.LAVASH_SIZE) * (2.0 / state.get_contact_count())
		if edge.length_squared() < 0.20:
			edge = Vector2.ZERO
		direction = state.transform.basis * Vector3(edge.x, 0.0, edge.y)
		direction.y = 0.0
	var speed: float = maxf(_previous_velocity.length(), state.linear_velocity.length())
	var push: Vector3 = direction.normalized() * clampf(speed * 0.34, 1.0, 1.7)
	_on_impact.call_deferred(edge, speed, state.transform.origin + Vector3.UP * 0.14, push)


func _on_impact(edge: Vector2, speed: float, source: Vector3, push: Vector3) -> void:
	var lost: Dictionary = _flow.register_impact(order_id, sequence, edge, speed)
	if not lost.is_empty():
		filling_spilled.emit(lost, source, push)


func _physics_process(_delta: float) -> void:
	var below_counter: bool = global_position.y < RULES.floor_access_max_y
	var outside_floor_view: bool = global_position.z < RULES.floor_access_min_z or absf(global_position.x) > RULES.floor_access_max_x
	if not RULES.reachable.has_point(global_position) or (below_counter and outside_floor_view):
		# Возвращаем тот же предмет; событие использует тот же номер падения.
		if not _impact_queued:
			_impact_queued = true
			_flow.register_fall(order_id, sequence)
		global_transform = Transform3D(Basis.IDENTITY, RULES.recovery_position)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		reset_physics_interpolation()
	_flow.update_floor_pose(order_id, sequence, global_position)
