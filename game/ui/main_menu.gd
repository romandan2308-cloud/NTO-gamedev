extends Control

const SHIFT_SCENE: PackedScene = preload("res://game/shift/shift.tscn")
const APPROACH_SECONDS: float = 0.8
const MENU_CAMERA_DISTANCE: float = 2.0

var _starting: bool = false
var _overview_position: Vector3
var _menu_position: Vector3
@onready var _rig: KitchenCameraRig = $World/Kitchen/CameraRig
@onready var _volume: HSlider = $Center/Menu/Volume

func _ready() -> void:
	if OS.has_feature("playtest") and "--qa-smoke" in OS.get_cmdline_user_args() and not get_tree().root.has_meta("qa_running"):
		get_tree().root.set_meta("qa_running",true)
		get_tree().root.call_deferred("add_child",load("res://game/qa/standalone_smoke.gd").new())
	_rig.set_cursor_look_enabled(false)
	_overview_position = _rig.camera.position
	var backward: Vector3 = _rig.camera.basis.z
	backward.y = 0.0
	_menu_position = _overview_position + backward.normalized() * MENU_CAMERA_DISTANCE
	_rig.camera.position = _menu_position
	var volume: float = SoundSettings.load_volume()
	_volume.set_value_no_signal(volume)
	SoundSettings.apply(volume)


func _on_volume_changed(value: float) -> void:
	SoundSettings.apply(value)
	$Center/Menu/VolumeLabel.text = "Громкость" if SoundSettings.save_volume(value) == OK else "Громкость не сохранена"


func _on_tutorial_pressed() -> void:
	TutorialController.checkpoint = 1
	get_tree().change_scene_to_file("res://game/tutorial/tutorial.tscn")


func _on_start_pressed() -> void:
	if _starting:
		return
	_starting = true
	$Center.hide()
	var approach := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	approach.tween_property(_rig.camera, "position", _overview_position, APPROACH_SECONDS)
	approach.tween_property($Background, "modulate:a", 0.0, APPROACH_SECONDS)
	await approach.finished
	# Tween завершается после обработки смены сцен. До начала следующего
	# кадра оставляем камеру меню активной, чтобы кухня не исчезала.
	await get_tree().process_frame
	var error: Error = get_tree().change_scene_to_packed(SHIFT_SCENE)
	if error != OK:
		_starting = false
		$Center.show()
		$Background.modulate.a = 1.0
		_rig.camera.position = _menu_position
		push_error("Не удалось открыть стартовую сцену: %s" % error_string(error))


func _on_exit_pressed() -> void:
	WindowMode.request_quit(true)
