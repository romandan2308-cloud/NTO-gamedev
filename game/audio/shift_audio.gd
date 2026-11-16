class_name ShiftAudio
extends Node
var _limiter: AudioEffectLimiter
var _shift: ShiftController
var players: Dictionary[StringName, AudioStreamPlayer] = {}
var _voice_queue: Array[AudioStream] = []

func configure(shift: ShiftController) -> void:
	_shift = shift
	_limiter = AudioEffectLimiter.new()
	_limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0,_limiter)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for entry: Array in [[&"rain",-20.0,true],[&"music",-22.0,true],[&"serve",-8.0,false],[&"fall",-10.0,false],[&"closing",-7.0,false]]:
		var player := AudioStreamPlayer.new()
		player.name = String(entry[0])
		player.stream = load("res://assets/audio/%s.wav" % entry[0])
		player.volume_db = entry[1]
		if entry[2]:
			var loop: AudioStreamWAV = player.stream.duplicate()
			loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
			player.stream = loop
		add_child(player)
		players[entry[0]] = player
		if entry[2]: player.play()
	var voice := AudioStreamPlayer.new()
	voice.name = "Owner"
	voice.volume_db = -3.0
	add_child(voice)
	players[&"owner"] = voice
	voice.finished.connect(_next_voice)
	players[&"closing"].finished.connect(_next_voice)
	shift.fulfillment.dish_served.connect(func(_id: StringName) -> void: players[&"serve"].play())
	shift.fulfillment.dish_fell.connect(func(_id: StringName) -> void: players[&"fall"].play())
	shift.session.pause_changed.connect(_pause)
	shift.session.phase_changed.connect(func(phase: ShiftSession.Phase) -> void:
		if phase == ShiftSession.Phase.REPORT:
			for player: AudioStreamPlayer in players.values(): player.stop()
			players[&"closing"].play())

func _pause(value: bool) -> void:
	for player: AudioStreamPlayer in players.values(): player.stream_paused = value
	_shift.grill._sound.stream_paused = value
	_shift.phone._sound.stream_paused = value
	_shift.phone._voice.stream_paused = value

func say_report(lines: Dictionary) -> void:
	if not is_inside_tree(): return
	for line: String in [lines.money,lines.service]:
		var key: String = ReportModel.RULES.lines.find_key(line)
		_voice_queue.append(load("res://assets/audio/owner_%s.wav" % key))
	if not players[&"closing"].playing: _next_voice()

func _next_voice() -> void:
	if not is_inside_tree() or _voice_queue.is_empty(): return
	players[&"owner"].stream = _voice_queue.pop_front()
	players[&"owner"].play()

func _exit_tree() -> void:
	for index: int in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
		if AudioServer.get_bus_effect(0,index) == _limiter: AudioServer.remove_bus_effect(0,index)
	_limiter = null
	_voice_queue.clear()
	for player: AudioStreamPlayer in players.values():
		player.stop()
		player.stream = null
