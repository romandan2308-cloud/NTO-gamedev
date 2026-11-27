@tool
extends Node3D
## Outdoor geometry is lit separately from the kitchen.

func _ready() -> void:
	for child: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		child.layers = 2
