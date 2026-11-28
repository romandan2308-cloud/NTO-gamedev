class_name KitchenViewMarker
extends Marker3D

@export_group("Наклон камеры за курсором")
@export_range(0.0, 10.0, 0.1, "suffix:°") var look_left_degrees: float = 2.0
@export_range(0.0, 10.0, 0.1, "suffix:°") var look_right_degrees: float = 2.0
@export_range(0.0, 10.0, 0.1, "suffix:°") var look_up_degrees: float = 1.0
@export_range(0.0, 10.0, 0.1, "suffix:°") var look_down_degrees: float = 1.0


func cursor_angles(cursor: Vector2) -> Vector2:
	var horizontal: float = look_left_degrees if cursor.x < 0.0 else look_right_degrees
	var vertical: float = look_up_degrees if cursor.y < 0.0 else look_down_degrees
	return Vector2(deg_to_rad(-cursor.y * vertical), deg_to_rad(-cursor.x * horizontal))
