class_name OrderReceipt
extends Control

signal modal_changed

const PAPER_MARGIN: float = 0.055
const CLIP_GAP: float = 0.027
const MAX_PRINT_PIXEL_SIZE: float = 0.00185
const INGREDIENT_ORDER: Array[String] = ["lavash", "meat", "addon", "sauce"]

var orders: OrderService
var session: ShiftSession
var order_id: StringName = &"1"
var _panel: ColorRect
var _heading: Label
var _text: Label
var _summaries: Dictionary[StringName, Button] = {}
var _cancel_button: Button
var _papers: Array[Label3D] = []
var _paper_ids: Array[StringName] = []
var _ingredient_categories: Dictionary[StringName, String] = {}
var shortcuts_visible: bool = false


func configure(model: OrderService, shift_session: ShiftSession, rack: Node3D, catalog: GameDataCatalog) -> void:
	orders = model
	session = shift_session
	for ingredient: IngredientDefinition in catalog.ingredients:
		_ingredient_categories[ingredient.id] = ingredient.category
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for index: int in range(QueueService.RULES.capacity):
		var paper: MeshInstance3D = rack.get_node("Paper%d" % index)
		var printout := Label3D.new()
		printout.name = "OrderPrint"
		printout.font = ThemeDB.fallback_font
		printout.font_size = 38
		printout.outline_size = 0
		printout.line_spacing = -3.0
		printout.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		printout.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		printout.modulate = Color(0.15, 0.09, 0.056)
		paper.add_child(printout)
		_papers.append(printout)
	orders.changed.connect(_on_orders_changed)
	_refresh_papers()
	_panel = ColorRect.new()
	_panel.name = "Modal"
	_panel.color = InterfaceStyle.SCRIM
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := InterfaceStyle.centered_card(_panel, &"ReceiptPaper")
	center.name = "CenterContainer"
	var box := VBoxContainer.new()
	box.name = "Content"
	box.add_theme_constant_override("separation", 8)
	center.add_child(box)
	_heading = Label.new()
	_heading.theme_type_variation = &"PaperHeading"
	_heading.add_theme_font_size_override("font_size", 29)
	box.add_child(_heading)
	var scroll := ScrollContainer.new()
	scroll.name = "TextScroll"
	scroll.custom_minimum_size = Vector2(630, 328)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_text = Label.new()
	_text.name = "Details"
	_text.theme_type_variation = &"PaperText"
	_text.add_theme_font_size_override("font_size", 20)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(_text)
	_cancel_button = _button(box, "Cancel", "Отменить заказ")
	_cancel_button.pressed.connect(_cancel)
	var close := _button(box, "Close", "Закрыть чек")
	close.theme_type_variation = &"PrimaryAction"
	close.pressed.connect(close_receipt)
	close_receipt()
	refresh()


func is_open() -> bool:
	return _panel != null and _panel.visible


func open_receipt(id: StringName = &"1") -> void:
	if not _can_act():
		return
	get_viewport().set_input_as_handled()
	if orders.snapshot(id).get("state") != "active":
		return
	order_id = id
	_panel.show()
	refresh()
	modal_changed.emit()


func close_receipt() -> void:
	get_viewport().set_input_as_handled()
	_panel.hide()
	# Closed modal retains no stale details.
	_heading.text = ""
	_text.text = ""
	modal_changed.emit()


func refresh() -> void:
	_sync_summaries()
	var order: Dictionary = orders.snapshot(order_id)
	if not is_open():
		return
	if order.get("state") != "active":
		close_receipt()
		return
	var guest: Dictionary = QueueService.GUESTS.profiles[order.guest_type]
	_heading.text = "Заказ №%s · %s" % [order_id, order.size_name]
	var lines: PackedStringArray = [guest.name, guest.line, ""]
	lines.append_array(_ingredient_names(order.lines))
	lines.append("Поджарка: %s" % ("обычная" if order.roast == &"normal" else "хрустящая"))
	if not StringName(order.board_id).is_empty():
		lines.append("Доска %s" % String(order.board_id).trim_prefix("board_"))
	elif order.state == "active":
		lines.append("Блюдо готовится" if orders.has_dish(order_id) else "Ожидает свободную доску")
	_text.text = "\n".join(lines)
	_cancel_button.disabled = not _can_act() or order.state != "active"


func _cancel() -> void:
	if _can_act():
		orders.cancel(order_id)


func open_at(global_point: Vector3) -> void:
	var nearest: StringName = &""
	var distance: float = INF
	for slot: int in _paper_ids.size():
		var paper := _papers[slot].get_parent() as Node3D
		var horizontal: float = absf(global_point.x - paper.global_position.x)
		if horizontal < distance:
			distance = horizontal
			nearest = _paper_ids[slot]
	if not nearest.is_empty():
		open_receipt(nearest)


func _on_orders_changed() -> void:
	_refresh_papers()
	refresh()


func _ingredient_names(recipe: Array[Dictionary]) -> PackedStringArray:
	var names := PackedStringArray()
	for category: String in INGREDIENT_ORDER:
		for line: Dictionary in recipe:
			if _ingredient_categories.get(line.id, "addon") == category:
				names.append(line.name)
	return names


func _refresh_papers() -> void:
	_paper_ids.clear()
	var slot: int = 0
	for order: Dictionary in orders.snapshots():
		if order.state != "active" or slot >= _papers.size():
			continue
		var board: StringName = order.board_id
		var status: String = "На доске %s" % String(board).trim_prefix("board_")
		if board.is_empty():
			status = "Готовится" if orders.has_dish(order.id) else "Ждёт доску"
		var header: String = "№%s  ·  %s" % [order.id, order.size_name]
		var crust: String = "Корочка: %s" % ("обычная" if order.roast == &"normal" else "хрустящая")
		var lines: PackedStringArray = [header, status]
		lines.append_array(_ingredient_names(order.lines))
		lines.append(crust)
		_paper_ids.append(order.id)
		_print_on_paper(slot, "\n".join(lines))
		_papers[slot].get_parent().show()
		slot += 1
	for index: int in range(slot, _papers.size()):
		_papers[index].text = ""
		_papers[index].get_parent().hide()


func _print_on_paper(slot: int, text: String) -> void:
	var printout: Label3D = _papers[slot]
	var paper := printout.get_parent() as MeshInstance3D
	var clip: MeshInstance3D = paper.get_parent().get_node("Clip%d" % slot)
	var sheet: AABB = paper.get_aabb()
	var clip_bounds: AABB = (paper.transform.affine_inverse() * clip.transform) * clip.get_aabb()
	var top: float = minf(sheet.end.y - PAPER_MARGIN, clip_bounds.position.y - CLIP_GAP)
	var width: float = sheet.size.x - 2.0 * PAPER_MARGIN
	var height: float = top - sheet.position.y - PAPER_MARGIN
	var ink: Vector2 = printout.font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, printout.font_size)
	ink.y += text.count("\n") * printout.line_spacing
	printout.position = Vector3(sheet.position.x + PAPER_MARGIN, top, sheet.end.z + 0.0035)
	printout.pixel_size = minf(MAX_PRINT_PIXEL_SIZE, minf(width / ink.x, height / ink.y))
	printout.text = text


func _can_act() -> bool:
	return session != null and not session.clock.paused and session.phase in [ShiftSession.Phase.READY, ShiftSession.Phase.TUTORIAL, ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING]


func _button(parent: Node, id: String, title: String) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.custom_minimum_size.y = 44
	button.add_theme_font_size_override("font_size", 22)
	parent.add_child(button)
	return button


func _sync_summaries() -> void:
	for id: StringName in _summaries.keys():
		if id not in _paper_ids:
			var old_button: Button = _summaries[id]
			remove_child(old_button)
			old_button.queue_free()
			_summaries.erase(id)
	for slot: int in _paper_ids.size():
		var id: StringName = _paper_ids[slot]
		if not _summaries.has(id):
			var summary := Button.new()
			summary.name = "ReceiptButton" if id == &"1" else "ReceiptButton" + String(id)
			summary.text = "Чек №%s" % id
			summary.size = Vector2(115, 44)
			summary.add_theme_font_size_override("font_size", 18)
			add_child(summary)
			move_child(summary, 0)
			summary.pressed.connect(open_receipt.bind(id))
			_summaries[id] = summary
		var button: Button = _summaries[id]
		button.visible = shortcuts_visible
		button.disabled = not _can_act()
		button.position = Vector2(24 + slot * 120, 86)
