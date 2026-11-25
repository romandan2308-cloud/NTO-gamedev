class_name FallingDishBody
extends RigidBody3D

const RULES: FallRules = preload("res://data/balance/fall_rules.tres")
var order_id: StringName
var sequence: int
var impact_notifications: int = 0
var _flow: OrderFulfillmentService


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
	var height: float = 0.34 if rolled else maxf(0.06, filling_top + 0.01)
	box.size = Vector3(0.86, height, 0.34) if rolled else Vector3(1.24, height, 0.74)
	collision.shape = box
	# Свёрнутый меш центрирован на 0,145, его нижняя кромка ниже origin.
	# Коллайдер охватывает изображение, а не оставляет кромку внутри стола.
	collision.position.y = 0.145 if rolled else height / 2.0 - 0.01
	add_child(collision)
	body_entered.connect(_contact)


func _contact(_body: Node) -> void:
	impact_notifications += 1
	_flow.register_fall(order_id, sequence)


func _physics_process(_delta: float) -> void:
	var below_counter: bool = global_position.y < RULES.floor_access_max_y
	var outside_floor_view: bool = global_position.z < RULES.floor_access_min_z or absf(global_position.x) > RULES.floor_access_max_x
	if not RULES.reachable.has_point(global_position) or (below_counter and outside_floor_view):
		# Возвращаем тот же предмет; событие использует тот же номер падения.
		_flow.register_fall(order_id, sequence)
		global_transform = Transform3D(Basis.IDENTITY, RULES.recovery_position)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		reset_physics_interpolation()
	_flow.update_floor_pose(order_id, sequence, global_position)
