class_name ShiftAudio
extends Node
var _limiter: AudioEffectLimiter
var _shift: ShiftController
var players: Dictionary[StringName, AudioStreamPlayer] = {}

func configure(shift: ShiftController) -> void:
	_shift = shift
	_limiter = AudioEffectLimiter.new()
	_limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0,_limiter)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rain: AudioStreamWAV = preload("res://assets/audio/rain.wav").duplicate()
	rain.loop_mode = AudioStreamWAV.LOOP_FORWARD
	rain.loop_end = roundi(rain.get_length() * rain.mix_rate)
	for entry: Array in [
		[&"rain", rain, -20.0, true],
		[&"music", preload("res://assets/audio/alexander-nakarada-bye-bye-brain.mp3"), -22.0, true],
		[&"serve", preload("res://assets/audio/serve.wav"), -8.0, false],
		[&"fall", preload("res://assets/audio/fall.wav"), -10.0, false],
		[&"closing", preload("res://assets/audio/closing.wav"), -7.0, false],
	]:
		var player := AudioStreamPlayer.new()
		player.name = String(entry[0])
		player.stream = entry[1]
		player.volume_db = entry[2]
		add_child(player)
		players[entry[0]] = player
		if entry[3]: player.play()
	var snap := AudioStreamPlayer.new()
	snap.name = "FillingSnap"
	snap.stream = preload("res://assets/audio/filling-snap.mp3")
	snap.volume_db = -12.0
	add_child(snap)
	players[&"filling"] = snap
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

func _exit_tree() -> void:
	for index: int in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
		if AudioServer.get_bus_effect(0,index) == _limiter: AudioServer.remove_bus_effect(0,index)
	_limiter = null
	for player: AudioStreamPlayer in players.values():
		player.stop()
		player.stream = null
