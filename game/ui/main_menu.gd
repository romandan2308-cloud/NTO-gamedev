extends Control

const SHIFT_SCENE: PackedScene = preload("res://game/shift/shift.tscn")


func _on_start_pressed() -> void:
	var error: Error = get_tree().change_scene_to_packed(SHIFT_SCENE)
	if error != OK:
		push_error("Не удалось открыть стартовую сцену: %s" % error_string(error))


func _on_exit_pressed() -> void:
	get_tree().quit()
