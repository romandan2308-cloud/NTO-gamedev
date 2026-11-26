class_name GuestDoor
extends Node3D

const INDOOR_DISTANCE: float = 1.13
const OUTDOOR_DISTANCE: float = 1.12
const EXIT_LANE_OFFSET: float = 0.69
const OPEN_ANGLE: float = -1.62
var _hinge: Node3D


func _ready() -> void:
	var frame := ArtShapes.material(Color("#354043"), 0.27, 0.57)
	var enamel := ArtShapes.material(Color("#245755"), 0.25, 0.58)
	var glass := ArtShapes.material(Color(0.21, 0.43, 0.53, 0.24), 0.15, 0.17)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pavement: Material = preload("res://assets/materials/kitchen_floor.tres")
	ArtShapes.box(self, "Landing", Vector3(1.36, 0.12, 1.70), Vector3(0, -0.072, -0.85), pavement)
	var brass := ArtShapes.material(Color("#e0a668"), 0.42, 0.36)
	for side: int in [-1, 1]:
		ArtShapes.box(self, "Jamb%d" % side, Vector3(0.09, 2.52, 0.19), Vector3(side * 0.61, 1.26, 0.0), frame)
	ArtShapes.box(self, "Header", Vector3(1.31, 0.12, 0.20), Vector3(0, 2.51, 0), frame)
	ArtShapes.box(self, "Threshold", Vector3(1.22, 0.03, 0.30), Vector3(0, 0.015, 0), brass)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position.x = 0.55
	add_child(_hinge)
	ArtShapes.box(_hinge, "KickPanel", Vector3(1.10, 0.82, 0.09), Vector3(-0.55, 0.45, 0), enamel)
	for edge: float in [-1.05, -0.05]:
		ArtShapes.box(_hinge, "Stile", Vector3(0.10, 1.57, 0.09), Vector3(edge, 1.61, 0), enamel)
	ArtShapes.box(_hinge, "Top", Vector3(1.10, 0.11, 0.09), Vector3(-0.55, 2.40, 0), enamel)
	ArtShapes.box(_hinge, "Pane", Vector3(0.93, 1.47, 0.035), Vector3(-0.55, 1.61, 0), glass)
	ArtShapes.box(_hinge, "Handle", Vector3(0.21, 0.045, 0.14), Vector3(-0.94, 1.04, 0.02), brass)
	var label := Label3D.new()
	label.font = InterfaceStyle.FONT
	label.name = "EntranceSign"
	label.text = "ВХОД"
	label.font_size = 43
	label.pixel_size = 0.004
	label.modulate = Color("#ffd794")
	label.outline_size = 6
	label.position = Vector3(1.33, 3.12, 0.42)
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(label)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.58, 0.25)
	light.omni_range = 1.65
	light.light_color = Color("#ffb679")
	light.light_energy = 0.43
	add_child(light)


func inside() -> Vector3:
	return transform * (Vector3.BACK * INDOOR_DISTANCE)


func outside() -> Vector3:
	return transform * (Vector3.FORWARD * OUTDOOR_DISTANCE)


func set_open(amount: float) -> void:
	_hinge.rotation.y = OPEN_ANGLE * smoothstep(0.0, 1.0, amount)


func openness() -> float:
	return _hinge.rotation.y / OPEN_ANGLE
