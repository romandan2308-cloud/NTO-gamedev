extends AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stream = preload("res://assets/audio/ui-click.mp3")
	volume_db = -12.0
	get_tree().node_added.connect(_watch)


func _watch(node: Node) -> void:
	if node is BaseButton:
		node.button_down.connect(play.bind(0.0))
	elif node is PopupMenu:
		node.id_pressed.connect(func(_id: int) -> void: play())
