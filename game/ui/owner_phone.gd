class_name OwnerPhone
extends Node

const FIRST_SHIFT_FLAG: StringName = &"owner_calls_started"
const RING_SECONDS: float = 1.5
const HINT_SECONDS: float = 7.0
const RING: AudioStreamWAV = preload("res://assets/audio/phone.wav")
const VOICE: AudioStreamMP3 = preload("res://assets/audio/owner-phone-murmur.mp3")
const CALLS: Array[Dictionary] = [
	{"at": 4.0, "pitch": 1.0, "text": "Зажми ПКМ, чтобы осмотреться. Нажми на чек на рейке."},
	{"at": 20.0, "pitch": 0.95, "text": "Зажми ЛКМ на стопке лаваша. Перенеси лист на доску с заказом."},
	{"at": 39.0, "pitch": 1.05, "text": "Нажми на продукт. Удерживай ЛКМ над лавашем и веди мышью."},
	{"at": 62.0, "pitch": 0.98, "text": "Нажми «Свернуть шаурму», затем нажимай на подсвеченные края."},
	{"at": 86.0, "pitch": 1.03, "text": "Нажми на свёрнутую шаурму и выбери гриль. Готовую отнеси на поднос."},
]

var _shift: ShiftController
var _station: KitchenFocusArea
var _first_shift: bool = false
var _next_call: int = 0
var _ringing: int = -1
var _last_tip: int = -1
var _answer_at: float = -1.0
var _show_until: float = -1.0
var _ring: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var _shortcut: Button
var _texture_view: SubViewport
var _bubble: Sprite3D
var _text: Label


func configure(shift: ShiftController) -> void:
	_shift = shift
	_station = shift.get_node("World/Kitchen/Stations/Phone")
	_ring = _make_player("OwnerRing", RING, -8.0)
	_voice = _make_player("OwnerMurmur", VOICE, -4.0)
	_build_bubble()

	_shortcut = Button.new()
	_shortcut.name = "OwnerCall"
	_shortcut.focus_mode = Control.FOCUS_NONE
	_shortcut.tooltip_text = "Посмотреть на телефон"
	shift.get_node("Overlay").add_child(_shortcut)
	_shortcut.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_shortcut.offset_left = 24.0
	_shortcut.offset_right = 254.0
	_shortcut.offset_top = -73.0
	_shortcut.offset_bottom = -31.0
	_shortcut.pressed.connect(_on_shortcut)
	_shortcut.hide()

	shift.session.phase_changed.connect(_on_phase_changed)
	shift.session.simulation_advanced.connect(_advance)
	shift.interaction.world_pressed.connect(_on_world_pressed)


func refresh() -> void:
	var visible: bool = _first_shift and _shift.session.phase == ShiftSession.Phase.SHIFT and _shift.preparation._can_work()
	_bubble.visible = visible and _show_until >= 0.0
	_shortcut.text = "Владелец звонит" if _ringing >= 0 else "Подсказка владельца"
	_shortcut.visible = visible and (_ringing >= 0 or (_bubble.visible and _shift._camera_rig.current_view != &"phone"))
	_shortcut.disabled = _shift.interaction.carrying_dish or _shift.interaction.dragging_lavash
	_shortcut.mouse_filter = Control.MOUSE_FILTER_IGNORE if _shortcut.disabled else Control.MOUSE_FILTER_STOP


func _on_phase_changed(phase: ShiftSession.Phase) -> void:
	if phase == ShiftSession.Phase.SHIFT:
		_first_shift = not get_tree().has_meta(FIRST_SHIFT_FLAG)
		get_tree().set_meta(FIRST_SHIFT_FLAG, true)
	else:
		_ringing = -1
		_show_until = -1.0
		_ring.stop()
		_voice.stop()
	refresh()


func _advance(_delta: float, elapsed: float) -> void:
	if not _first_shift or _shift.session.phase != ShiftSession.Phase.SHIFT:
		return
	if _show_until >= 0.0 and elapsed >= _show_until:
		_show_until = -1.0
		_voice.stop()
	if not _shift.preparation._can_work():
		refresh()
		return
	if _ringing >= 0 and elapsed >= _answer_at:
		if elapsed < _answer_at + HINT_SECONDS:
			_show_tip(_ringing, elapsed)
		else:
			_ringing = -1
			_ring.stop()
	if _ringing < 0 and _show_until < 0.0:
		while _next_call < CALLS.size() and elapsed >= float(CALLS[_next_call].at):
			var index: int = _next_call
			_next_call += 1
			var answer_at: float = float(CALLS[index].at) + RING_SECONDS
			if elapsed >= answer_at + HINT_SECONDS:
				continue
			if elapsed >= answer_at:
				_show_tip(index, elapsed)
			else:
				_ringing = index
				_answer_at = answer_at
				_ring.play()
			break
	refresh()


func _on_shortcut() -> void:
	if not _shift.preparation._can_work() or _shortcut.disabled:
		return
	_shift._on_view_requested(&"phone")
	_answer_or_replay()


func _on_world_pressed(target: KitchenFocusArea, _position: Vector3) -> void:
	if target == _station and not _shift.interaction.carrying_dish:
		_answer_or_replay()


func _answer_or_replay() -> void:
	if not _first_shift or _shift.session.phase != ShiftSession.Phase.SHIFT or not _shift.preparation._can_work():
		return
	var index: int = _ringing if _ringing >= 0 else _last_tip
	if index >= 0 and _show_until < 0.0:
		_show_tip(index, _shift.session.shift_elapsed_seconds)
	refresh()


func _show_tip(index: int, elapsed: float) -> void:
	_ringing = -1
	_ring.stop()
	_last_tip = index
	_show_until = elapsed + HINT_SECONDS
	_text.text = CALLS[index].text
	_texture_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_voice.pitch_scale = CALLS[index].pitch
	_voice.play()


func _make_player(node_name: String, stream: AudioStream, volume: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = node_name
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.stream = stream
	player.volume_db = volume
	player.unit_size = 6.0
	player.max_distance = 14.0
	_station.add_child(player)
	return player


func _exit_tree() -> void:
	for player: AudioStreamPlayer3D in [_ring, _voice]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null


func _build_bubble() -> void:
	_texture_view = SubViewport.new()
	_texture_view.name = "OwnerHintTexture"
	_texture_view.size = Vector2i(640, 340)
	_texture_view.disable_3d = true
	_texture_view.transparent_bg = true
	_texture_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_texture_view)

	var outline := PackedVector2Array()
	for step: int in 96:
		if step > 35 and step < 42:
			continue
		var angle := TAU * step / 96.0
		outline.append(Vector2(320, 152) + Vector2.from_angle(angle) * Vector2(302, 140))
		if step == 35:
			outline.append(Vector2(77, 324))

	var shadow := Polygon2D.new()
	shadow.polygon = outline
	shadow.position = Vector2(0, 6)
	shadow.color = Color("#23313b57")
	shadow.antialiased = true
	_texture_view.add_child(shadow)

	var paper := Polygon2D.new()
	paper.polygon = outline
	paper.antialiased = true
	var shades := PackedColorArray()
	for point: Vector2 in outline:
		shades.append(Color("#ffffff").lerp(Color("#ebedf0"), point.y / 324.0))
	paper.vertex_colors = shades
	_texture_view.add_child(paper)

	var edge := Line2D.new()
	edge.points = outline
	edge.closed = true
	edge.width = 2.0
	edge.default_color = Color("#ffffff")
	edge.antialiased = true
	_texture_view.add_child(edge)

	var title := Label.new()
	title.position = Vector2(100, 56)
	title.size = Vector2(440, 31)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = "Владелец"
	title.add_theme_font_override("font", InterfaceStyle.FONT)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#455260"))
	_texture_view.add_child(title)

	_text = Label.new()
	_text.name = "Message"
	_text.position = Vector2(94, 91)
	_text.size = Vector2(452, 130)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 31)
	_text.add_theme_constant_override("line_spacing", 4)
	_text.add_theme_color_override("font_color", Color("#212b35"))
	_texture_view.add_child(_text)

	_bubble = Sprite3D.new()
	_bubble.name = "OwnerHint"
	_bubble.position = Vector3(0.04, 0.73, 0.28)
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.pixel_size = 0.00205
	_bubble.texture = _texture_view.get_texture()
	_bubble.hide()
	_station.add_child(_bubble)
