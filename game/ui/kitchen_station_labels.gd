extends Control

const PROTECTED_HUD: Array[NodePath] = [
	^"Margin", ^"Navigation/ReturnToOverview", ^"PreparationStatus", ^"GrillIndicators",
	^"GrillStatus", ^"PhoneSubtitles", ^"PhoneButton", ^"ReceiptButton", ^"ReceiptButton2",
]
const OFFSETS: Array[float] = [0.0, -25.0, 25.0, -50.0]

var _shift: ShiftController
var _anchors: Array[Label3D] = []
var _badges: Dictionary[Label3D, PanelContainer] = {}


func configure(shift: ShiftController) -> void:
	_shift = shift
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.10, 0.13, 0.96)
	style.border_color = Color(0.35, 0.42, 0.46)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(4.0)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	for station: Node in shift.get_node("World/Kitchen/Stations").get_children():
		if not station is KitchenFocusArea:
			continue
		var anchor := station.get_node_or_null("Label") as Label3D
		if anchor == null:
			continue
		var badge := PanelContainer.new()
		badge.name = station.name
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("panel", style)
		var caption := Label.new()
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_font_size_override("font_size", 16)
		if station.station_id in [&"board_1", &"board_2"]:
			caption.add_theme_color_override("font_color", Color(1.0, 0.8, 0.51))
			_anchors.push_front(anchor)
		else:
			_anchors.append(anchor)
		badge.add_child(caption)
		badge.hide()
		add_child(badge)
		_badges[anchor] = badge


## Рисует цельные подписи в экранных координатах, не перекрывая рабочие панели.
func _process(_delta: float) -> void:
	visible = not _shift.session.clock.paused and not _shift.interaction._ui_blocked and _shift.session.phase != ShiftSession.Phase.REPORT
	if not visible:
		return
	var reserved: Array[Rect2] = []
	var overlay: CanvasLayer = get_parent()
	for path: NodePath in PROTECTED_HUD:
		var panel := overlay.get_node_or_null(path) as Control
		if panel != null and panel.is_visible_in_tree():
			reserved.append(panel.get_global_rect().grow(4.0))
	var camera: Camera3D = _shift._camera_rig.camera
	var bounds: Rect2 = get_viewport_rect().grow(-8.0)
	for anchor: Label3D in _anchors:
		var badge: PanelContainer = _badges[anchor]
		if not camera.is_position_in_frustum(anchor.global_position):
			badge.hide()
			continue
		var caption: Label = badge.get_child(0)
		var title: String = anchor.text.strip_edges().replace("\nЗаказ ", " · ").replace("\n", " ")
		if title.is_empty():
			badge.hide()
			continue
		if caption.text != title:
			caption.text = title
		var size: Vector2 = badge.get_combined_minimum_size().ceil()
		var center: Vector2 = camera.unproject_position(anchor.global_position)
		var placed: bool = false
		for offset: float in OFFSETS:
			var rect := Rect2((center - size * 0.5 + Vector2(0.0, offset)).round(), size)
			if bounds.encloses(rect) and not _overlaps(rect, reserved):
				badge.position = rect.position
				badge.size = rect.size
				reserved.append(rect.grow(3.0))
				placed = true
				break
		badge.visible = placed


func _overlaps(rect: Rect2, reserved: Array[Rect2]) -> bool:
	for other: Rect2 in reserved:
		if rect.intersects(other):
			return true
	return false
