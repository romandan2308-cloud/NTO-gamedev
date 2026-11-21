class_name RunChoice
extends PanelContainer

func _ready() -> void:
	theme_type_variation = &"ModalCard"
	custom_minimum_size = Vector2(520, 260)
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -260.0
	offset_right = 260.0
	offset_top = -150.0
	offset_bottom = 110.0
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	add_child(box)
	var title := Label.new()
	title.text = "Новая смена"
	title.theme_type_variation = &"UiHeading"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)
	for entry: Array in [["Tutorial", "С обучением", "res://game/tutorial/tutorial.tscn"], ["Direct", "Сразу смена", "res://game/shift/shift.tscn"]]:
		var button := Button.new()
		button.name = entry[0]
		button.text = entry[1]
		if entry[0] == "Direct":
			button.theme_type_variation = &"PrimaryAction"
		button.custom_minimum_size.y = 56
		box.add_child(button)
		button.pressed.connect(func() -> void:
			if entry[0] == "Tutorial": TutorialController.checkpoint = 1
			get_tree().paused = false
			get_tree().change_scene_to_file(entry[2]))
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = "Назад"
	box.add_child(cancel)
	cancel.pressed.connect(queue_free)
