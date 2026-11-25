class_name FallRules
extends Resource

@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#5-перенос-и-состояния-блюда"
@export var mass: float = 0.5 # kg, временная физическая настройка
@export var bounce: float = 0.35
@export var friction: float = 0.65
@export var reachable: AABB = AABB(Vector3(-4.4, -2, -2.8), Vector3(8.8, 6.0, 6.2))
@export var recovery_position: Vector3 = Vector3(0, 0.08, 2.8)
@export var floor_access_min_z: float = 1.95 # за шкафами предмет недоступен
@export var floor_access_max_y: float = 0.5
@export var floor_access_max_x: float = 3.0
