class_name AudioTestCleanup
extends RefCounted

static func finish(tree: SceneTree, code: int = 0) -> void:
	var players: Array[Node] = tree.root.find_children("*","AudioStreamPlayer",true,false)
	for player: AudioStreamPlayer in players:
		player.stop()
		player.stream = null
	if tree.current_scene != null: tree.current_scene.queue_free()
	await tree.process_frame
	var until: int = Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < until:
		await tree.create_timer(0.03,true,false,true).timeout
	tree.quit(code)
