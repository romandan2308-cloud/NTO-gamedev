extends Control

const SHIFT_SCENE: PackedScene = preload("res://game/shift/shift.tscn")


func _ready() -> void:
	if OS.has_feature("playtest") and "--qa-smoke" in OS.get_cmdline_user_args() and not get_tree().root.has_meta("qa_running"):
		get_tree().root.set_meta("qa_running",true)
		get_tree().root.call_deferred("add_child",load("res://game/qa/standalone_smoke.gd").new())
	SoundSettings.apply(SoundSettings.load_volume())
	var box: VBoxContainer = $Center/Menu
	$Center/Menu/StartButton.text = "Сразу смена"
	var tutorial := Button.new()
	tutorial.name = "TutorialButton"
	tutorial.text = "С обучением"
	tutorial.custom_minimum_size.y = 56
	tutorial.add_theme_font_size_override("font_size", 22)
	box.add_child(tutorial)
	box.move_child(tutorial, 3)
	tutorial.pressed.connect(func() -> void:
		TutorialController.checkpoint = 1
		get_tree().change_scene_to_file("res://game/tutorial/tutorial.tscn"))
	var label := Label.new()
	label.text = "Громкость"
	box.add_child(label)
	var volume := HSlider.new()
	volume.name = "Volume"
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.01
	volume.value = SoundSettings.load_volume()
	volume.custom_minimum_size.y = 32
	box.add_child(volume)
	volume.value_changed.connect(func(value: float) -> void:
		SoundSettings.apply(value)
		if SoundSettings.save_volume(value) != OK: label.text = "Не удалось сохранить громкость")

func _on_start_pressed() -> void:
	var error: Error = get_tree().change_scene_to_packed(SHIFT_SCENE)
	if error != OK:
		push_error("Не удалось открыть стартовую сцену: %s" % error_string(error))


func _on_exit_pressed() -> void:
	get_tree().quit()
