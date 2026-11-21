class_name ReportPanel
extends Control
var _shift: ShiftController
var _text: Label
var _details: Label
var _owner: Label

func configure(shift: ShiftController) -> void:
	_shift = shift
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = InterfaceStyle.BACKDROP
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := Label.new()
	title.text = "Смена завершена"
	title.theme_type_variation = &"UiHeading"
	title.position = Vector2(40, 25)
	title.add_theme_font_size_override("font_size", 30)
	add_child(title)
	var scroll := ScrollContainer.new()
	scroll.theme_type_variation = &"ReportSurface"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 40.0
	scroll.offset_top = 80.0
	scroll.offset_right = -40.0
	scroll.offset_bottom = -130.0
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 16)
	scroll.add_child(box)
	_text = _label(box, "Summary")
	_details = _label(box, "Reasons")
	_owner = _label(box, "Owner")
	var menu := Button.new()
	menu.name = "MenuButton"
	menu.text = "В меню"
	_add_footer_button(menu, 40.0)
	menu.pressed.connect(shift._on_back_pressed)
	var details := Button.new()
	details.name = "DetailsButton"
	details.text = "Причины оценок"
	_add_footer_button(details, 310.0)
	details.pressed.connect(func() -> void: _details.visible = not _details.visible)
	var replay := Button.new()
	replay.name = "ReplayButton"
	replay.text = "Ещё смена"
	replay.theme_type_variation = &"PrimaryAction"
	_add_footer_button(replay, 580.0)
	replay.pressed.connect(func() -> void:
		if has_node("RunChoice"): return
		var choice := RunChoice.new()
		choice.name = "RunChoice"
		add_child(choice))
	hide()


func _add_footer_button(button: Button, left: float) -> void:
	add_child(button)
	button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	button.offset_left = left
	button.offset_right = left + 250.0
	button.offset_top = -100.0
	button.offset_bottom = -50.0


func show_result() -> void:
	var data: Dictionary = _shift.summary.snapshot()
	if data.is_empty(): return
	_text.text = "ФИНАНСЫ\nВыручка: %.2f · расходы: %.2f · прибыль: %.2f\nВключено в расходы (не вычитается повторно):\nРассыпано/удалено %.2f · испорчено %.2f · выброшенные блюда %.2f · незавершённые блюда %.2f\n\nОБСЛУЖИВАНИЕ\nВыдано: %d · успешно: %d · отменено: %d · незавершено: %d\nСреднее довольство: %s\nПредварительная оценка обслуживания: %s\nФормула: сумма оценок выданных / все прибывшие. Отмены учитываются как 0." % [data.revenue, data.expenses, data.profit, data.breakdown.waste, data.breakdown.spoiled, data.breakdown.discarded, data.breakdown.unfinished, data.served.size(), data.successful, data.cancelled.size(), data.unfinished.size(), "Недостаточно данных" if data.mean_rating == null else "%.1f" % data.mean_rating, "Недостаточно данных" if data.service_rating == null else "%.1f" % data.service_rating]
	var lines := PackedStringArray()
	for result: Dictionary in data.results:
		for reason: Dictionary in result.get("reasons", []): lines.append("%s: −%s" % [reason.text, str(reason.penalty)])
	_details.text = "Причины: " + ("нет оценённых ошибок" if lines.is_empty() else "\n" + "\n".join(lines))
	_details.hide()
	_owner.text = ""
	z_index = 30
	get_parent().move_child(self,-1)
	show()
	# Ответ владельца появляется после открытия самого отчёта.
	call_deferred("_owner_call", data)

func _owner_call(data: Dictionary) -> void:
	if not is_inside_tree(): return
	var lines: Dictionary = ReportModel.reactions(data)
	if _shift.audio != null: _shift.audio.say_report(lines)
	_owner.text = "Владелец — о деньгах: %s\nО гостях: %s" % [lines.money, lines.service]

func _label(parent: Node, id: String) -> Label:
	var label := Label.new()
	label.name = id
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 20)
	parent.add_child(label)
	return label
