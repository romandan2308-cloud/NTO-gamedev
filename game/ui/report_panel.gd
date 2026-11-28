class_name ReportPanel
extends Control

const GOLD := Color("#ffbc6c")
const TEAL := Color("#73c5b3")
const TRACK := Color("#303b47")
const MUTED := Color("#b0bcc5")

var _shift: ShiftController
var _bars: Dictionary[StringName, ProgressBar] = {}
var _service_label: Label
var _details: PanelContainer
var _reasons: Label
var _owner: Label


func configure(shift: ShiftController) -> void:
	_shift = shift
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = InterfaceStyle.BACKDROP
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.name = "Frame"
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", 20)
	margin.add_child(layout)
	var title: Label = _label(layout, &"Title", "Итоги смены", 34)
	title.theme_type_variation = &"UiHeading"
	var scroll := ScrollContainer.new()
	scroll.name = "Ratings"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var overall: VBoxContainer = _card(content, &"OverallCard")
	_add_rating(overall, &"Overall", "Общий результат", GOLD, 26,
		"Средняя оценка обслуживания, заработка и использования продуктов.")
	var metrics: VBoxContainer = _card(content, &"MetricsCard")
	_service_label = _add_rating(metrics, &"Service", "Качество обслуживания", TEAL, 17,
		"Учитывает довольство всех гостей, включая тех, кто остался без заказа.")
	_add_rating(metrics, &"Earnings", "Заработок", TEAL, 17,
		"Прибыль после вычета расходов. Полная шкала соответствует цели по прибыли за смену.")
	_add_rating(metrics, &"Expenses", "Расходы продуктов", TEAL, 17,
		"Чем больше продуктов пошло в выданные заказы, тем выше оценка.")
	_details = PanelContainer.new()
	_details.name = "Details"
	_details.theme_type_variation = &"ModalCard"
	content.add_child(_details)
	var details_text := VBoxContainer.new()
	details_text.add_theme_constant_override("separation", 12)
	_details.add_child(details_text)
	_reasons = _label(details_text, &"Reasons", "", 17)
	_owner = _label(details_text, &"Owner", "", 17)
	_owner.add_theme_color_override("font_color", MUTED)
	_details.hide()
	var footer := HBoxContainer.new()
	footer.name = "Footer"
	footer.add_theme_constant_override("separation", 12)
	layout.add_child(footer)
	_footer_button(footer, &"MenuButton", "В меню").pressed.connect(shift._on_back_pressed)
	_footer_button(footer, &"DetailsButton", "Причины оценок").pressed.connect(func() -> void:
		_details.visible = not _details.visible
		if _details.visible:
			scroll.ensure_control_visible.call_deferred(_details))
	var replay: Button = _footer_button(footer, &"ReplayButton", "Ещё смена")
	replay.theme_type_variation = &"PrimaryAction"
	replay.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://game/shift/shift.tscn"))
	hide()


func show_result() -> void:
	var data: Dictionary = _shift.summary.snapshot()
	if data.is_empty():
		return
	var ratings: Dictionary = ReportModel.ratings(data)
	for id: StringName in _bars:
		_bars[id].value = ratings[id]
	_service_label.text = "Качество обслуживания · без заказов" if data.service_rating == null else "Качество обслуживания"
	var reasons := PackedStringArray(ReportModel.reason_counts(data).keys())
	if not data.cancelled.is_empty():
		reasons.append("Были отменённые заказы")
	if not data.unfinished.is_empty():
		reasons.append("Некоторые заказы остались незавершёнными")
	_reasons.text = "Ошибки не зафиксированы." if reasons.is_empty() else "• " + "\n• ".join(reasons)
	var lines: Dictionary = ReportModel.reactions(data)
	_owner.text = "%s\n%s" % [lines.money, lines.service]
	_details.hide()
	z_index = 30
	get_parent().move_child(self, -1)
	show()


func _add_rating(parent: Control, id: StringName, caption: String, color: Color, height: int, hint: String) -> Label:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var label: Label = _label(row, &"Caption", caption, height + 3)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = hint
	var bar := ProgressBar.new()
	bar.name = String(id) + "Bar"
	bar.custom_minimum_size.y = height
	bar.step = 0.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.tooltip_text = hint
	bar.add_theme_stylebox_override("background", _bar_style(TRACK))
	bar.add_theme_stylebox_override("fill", _bar_style(color))
	row.add_child(bar)
	_bars[id] = bar
	return label


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	return style


func _card(parent: Control, id: StringName) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = id
	panel.theme_type_variation = &"ModalCard"
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


func _footer_button(footer: HBoxContainer, id: StringName, caption: String) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(button)
	return button


func _label(parent: Control, id: StringName, caption: String, size: int) -> Label:
	var label := Label.new()
	label.name = id
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label
