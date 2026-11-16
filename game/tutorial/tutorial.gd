extends Control

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color(0.075, 0.095, 0.12)
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.position = Vector2(300, 200)
	box.custom_minimum_size = Vector2(680, 0)
	box.add_theme_constant_override("separation", 30)
	add_child(box)
	var label := Label.new()
	label.text = "Обучение пока не подключено\nВременный экран. Можно начать самостоятельную смену."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 23)
	box.add_child(label)
	for entry: Array in [["Direct", "Сразу смена", "res://game/shift/shift.tscn"], ["Back", "В меню", "res://game/ui/main_menu.tscn"]]:
		var button := Button.new()
		button.name = entry[0]
		button.text = entry[1]
		button.custom_minimum_size.y = 56
		box.add_child(button)
		button.pressed.connect(func() -> void: get_tree().change_scene_to_file(entry[2]))
