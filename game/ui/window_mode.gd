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
	# Scene startup can give the next frame a large delta. Give the mixer
	# actual elapsed time to release playback before shutting down the engine.
	var audio_drained_at: int = Time.get_ticks_msec() + 220
	while Time.get_ticks_msec() < audio_drained_at:
		await tree.process_frame
	tree.quit()


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN
