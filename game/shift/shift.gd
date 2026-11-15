extends Node3D

const MAIN_MENU_PATH: String = "res://game/ui/main_menu.tscn"


func _on_back_pressed() -> void:
	var error: Error = get_tree().change_scene_to_file(MAIN_MENU_PATH)
	if error != OK:
		push_error("Не удалось открыть главное меню: %s" % error_string(error))
