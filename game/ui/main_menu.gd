extends Control

const SHIFT_SCENE: PackedScene = preload("res://game/shift/shift.tscn")
const ARTWORK: Texture2D = preload("res://assets/textures/ui/menu_rainy_kiosk.png")

var _background: ShaderMaterial
var _parallax: Vector2 = Vector2.ZERO
var _animation_time: float = 0.0

@onready var _volume: HSlider = $Center/Menu/Volume

func _ready() -> void:
	if OS.has_feature("playtest") and "--qa-smoke" in OS.get_cmdline_user_args() and not get_tree().root.has_meta("qa_running"):
		get_tree().root.set_meta("qa_running",true)
		get_tree().root.call_deferred("add_child",load("res://game/qa/standalone_smoke.gd").new())
	_background = $Background.material.duplicate() as ShaderMaterial
	$Background.material = _background
	_background.set_shader_parameter(&"artwork", ARTWORK)
	resized.connect(_fit_background)
	_fit_background()
	var volume: float = SoundSettings.load_volume()
	_volume.set_value_no_signal(volume)
	SoundSettings.apply(volume)


func _fit_background() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var relative_aspect: float = (size.x / size.y) / (float(ARTWORK.get_width()) / ARTWORK.get_height())
	_background.set_shader_parameter(&"framing", Vector2(minf(1.0, relative_aspect), minf(1.0, 1.0 / relative_aspect)))


func _process(delta: float) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var pointer: Vector2 = get_local_mouse_position()
	var target: Vector2 = Vector2.ZERO
	if get_window().has_focus() and Rect2(Vector2.ZERO, size).has_point(pointer):
		target = pointer / size * 2.0 - Vector2.ONE
	_parallax = _parallax.lerp(target, 1.0 - exp(-5.0 * delta))
	_animation_time += delta
	_background.set_shader_parameter(&"parallax", _parallax)
	_background.set_shader_parameter(&"animation_time", _animation_time)


func _on_volume_changed(value: float) -> void:
	SoundSettings.apply(value)
	$Center/Menu/VolumeLabel.text = "Громкость" if SoundSettings.save_volume(value) == OK else "Громкость не сохранена"


func _on_tutorial_pressed() -> void:
	TutorialController.checkpoint = 1
	get_tree().change_scene_to_file("res://game/tutorial/tutorial.tscn")


func _on_start_pressed() -> void:
	var error: Error = get_tree().change_scene_to_packed(SHIFT_SCENE)
	if error != OK:
		push_error("Не удалось открыть стартовую сцену: %s" % error_string(error))


func _on_exit_pressed() -> void:
	get_tree().quit()
