extends Node

var _quitting: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_quit()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			request_quit()
		KEY_F11:
			get_viewport().set_input_as_handled()
			_toggle_fullscreen()


func request_quit(play_exit_click: bool = false) -> void:
	if _quitting:
		return
	_quitting = true
	var tree: SceneTree = get_tree()
	if play_exit_click:
		await tree.create_timer(0.12, true, false, true).timeout
	for node: Node in tree.root.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		player.stream_paused = false
		player.stop()
		player.stream = null
	if tree.current_scene != null:
		tree.current_scene.queue_free()
	# Let the mixer release the stopped playback before shutting down the engine.
	await tree.create_timer(0.22, true, false, true).timeout
	tree.quit()


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN
