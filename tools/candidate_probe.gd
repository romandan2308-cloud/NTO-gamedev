extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if OS.has_feature("playtest") or not OS.has_feature("candidate"):
		push_error("Неверная конфигурация технического кандидата")
		quit(1)
		return
	if ResourceLoader.exists("res://game/qa/standalone_smoke.gd"):
		push_error("В игровой пакет попал диагностический сценарий")
		quit(1)
		return
	if not ResourceLoader.exists("res://game/preparation/kitchen_solids.gd"):
		push_error("В кандидат не попали исправленные поверхности T41")
		quit(1)
		return
	var external_source: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--qa-source="):
			external_source = argument.trim_prefix("--qa-source=")
	if not external_source.is_absolute_path() or not FileAccess.file_exists(external_source):
		push_error("Проверке нужен внешний QA-драйвер, исключённый из игрового пакета")
		quit(1)
		return
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(external_source)
	if script.reload() != OK:
		quit(1)
		return
	print("PASS: кандидат без playtest и встроенной QA, исправления T41 упакованы")
	root.add_child(script.new())
