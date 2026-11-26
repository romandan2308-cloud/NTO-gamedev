class_name ShiftWallClock
extends Node3D

const OPEN_HOUR: float = 20.0
const CLOSE_HOUR: float = 22.0
var progress: float = 0.0
var _hour: Node3D
var _minute: Node3D


func _ready() -> void:
	var rim := ArtShapes.material(Color("#635043"), 0.65, 0.43)
	var wall_basis: Basis = basis.inverse()
	var mount := ArtShapes.box(self, "WallMount", Vector3(0.39, 0.15, 0.17), wall_basis * Vector3(0.22, 0, -0.047), rim)
	mount.basis = wall_basis
	_disc("Rim", 0.48, 0.14, 0.0, rim)
	var dial := ArtShapes.material(Color("#f4e5c8"))
	dial.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc("Dial", 0.441, 0.02, 0.078, dial)
	var ink := ArtShapes.material(Color("#283139"))
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var closing := ArtShapes.material(Color("#bd4932"))
	closing.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for tick: int in 12:
		var angle: float = TAU * tick / 12.0
		var center := Vector3(sin(angle), cos(angle), 0) * 0.393 + Vector3.FORWARD * -0.10
		var major: bool = tick % 3 == 0 or tick == int(CLOSE_HOUR) % 12
		var mark := ArtShapes.box(self, "Tick%d" % tick, Vector3(0.025 if major else 0.014, 0.060 if major else 0.035, 0.006),
			center, closing if tick == int(CLOSE_HOUR) % 12 else ink)
		mark.rotation.z = -angle
		if tick % 3 == 0:
			_label(str(12 if tick == 0 else tick), center * Vector3(0.75, 0.75, 1), 20, Color("#283139"))
	_label("ЗАКРЫТИЕ", Vector3(-0.158, 0.176, 0.105), 16, Color("#9e392b"))
	_label("22:00", Vector3(0, -0.201, 0.105), 27, Color("#9e392b"))
	_hour = _hand("Hour", 0.227, 0.035, 0.115, ink)
	_minute = _hand("Minute", 0.321, 0.020, 0.129, ink)
	_disc("Pin", 0.026, 0.018, 0.142, closing)
	set_progress(0.0)


func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	var hour: float = lerpf(OPEN_HOUR, CLOSE_HOUR, progress)
	_hour.rotation.z = -TAU * hour / 12.0
	_minute.rotation.z = -TAU * fposmod(hour, 1.0)


func _disc(id: String, radius: float, depth: float, front: float, material: Material) -> void:
	ArtShapes.cylinder(self, id, radius, depth, Vector3(0, 0, front), material, 48).rotation.x = PI * 0.5


func _hand(id: String, length: float, width: float, front: float, material: Material) -> Node3D:
	var axis := Node3D.new()
	axis.name = id
	add_child(axis)
	ArtShapes.box(axis, "Needle", Vector3(width, length, 0.010), Vector3(0, length * 0.40, front), material)
	return axis


func _label(caption: String, at: Vector3, size: int, color: Color) -> void:
	var label := Label3D.new()
	label.font = InterfaceStyle.FONT
	label.font_size = size
	label.pixel_size = 0.003
	label.position = at
	label.text = caption
	label.outline_size = 0
	label.modulate = color
	add_child(label)
