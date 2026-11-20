class_name OrderReceipt
extends Control

signal modal_changed

var orders: OrderService
var session: ShiftSession
var order_id: StringName = &"1"
var _panel: ColorRect
var _text: Label
var _summaries: Dictionary[StringName, Button] = {}
var _message: Label
var _cancel_button: Button
var _papers: Array[Label3D] = []
var _assembly_cards: HBoxContainer
var _assembly_printouts: Array[Label] = []
var _rig: KitchenCameraRig


func configure(model: OrderService, shift_session: ShiftSession, rack: Node3D, rig: KitchenCameraRig) -> void:
	orders = model
	session = shift_session
	_rig = rig
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_summaries()
	for index: int in range(QueueService.RULES.capacity):
		var paper: MeshInstance3D = rack.get_node("Paper%d" % index)
		var printout := Label3D.new()
		printout.name = "OrderPrint"
		printout.position = Vector3(-0.47, 0.395, 0.016)
		printout.pixel_size = 0.00185
		printout.font_size = 32
		printout.outline_size = 0
		printout.line_spacing = 1.0
		printout.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		printout.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		printout.modulate = Color(0.15, 0.09, 0.056)
		paper.add_child(printout)
		_papers.append(printout)
	_build_assembly_cards()
	rig.view_changed.connect(func(_id: StringName) -> void: _refresh_papers())
	orders.changed.connect(_refresh_papers)
	_refresh_papers()
	_panel = ColorRect.new()
	_panel.name = "Modal"
	_panel.color = Color(0.02, 0.03, 0.04, 0.98)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.name = "CenterContainer"
	_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.name = "Content"
	box.custom_minimum_size = Vector2(700, 0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	var scroll := ScrollContainer.new()
	scroll.name = "TextScroll"
	scroll.custom_minimum_size = Vector2(850,340)
	box.add_child(scroll)
	_text = Label.new()
	_text.name = "Details"
	_text.add_theme_font_size_override("font_size", 22)
	_text.custom_minimum_size.x = 820
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(_text)
	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 20)
	box.add_child(_message)
	_cancel_button = _button(box, "Cancel", "Отменить заказ")
	_cancel_button.pressed.connect(_cancel)
	_button(box, "Close", "Закрыть чек").pressed.connect(close_receipt)
	close_receipt()
	refresh()


func is_open() -> bool:
	return _panel != null and _panel.visible


func open_receipt(id: StringName = &"1") -> void:
	if not _can_act():
		return
	get_viewport().set_input_as_handled()
	if orders.snapshot(id).is_empty():
		return
	order_id = id
	_message.text = ""
	_panel.show()
	refresh()
	modal_changed.emit()


func close_receipt() -> void:
	get_viewport().set_input_as_handled()
	_panel.hide()
	# Closed modal retains no stale details.
	_text.text = ""
	_message.text = ""
	modal_changed.emit()


func refresh() -> void:
	_sync_summaries()
	_update_assembly_visibility()
	var order: Dictionary = orders.snapshot(order_id)
	for id: StringName in _summaries:
		var order_state: Dictionary = orders.snapshot(id)
		var state: String = order_state.state
		_summaries[id].text = "Чек №%s%s" % [id, " ×" if state == "cancelled" else " ✓" if state == "served" else ""]
		_summaries[id].disabled = not _can_act()
		var patience: ProgressBar = _summaries[id].get_node("Patience")
		patience.size = Vector2(115,6)
		patience.visible = state == "active"
		var waited: float = session.shift_elapsed_seconds - order_state.arrived_at
		patience.value = 100.0 * (1.0 - SatisfactionModel.waiting_fraction(waited, order_state.patience_seconds))
	if not is_open():
		return
	var guest: Dictionary = QueueService.GUESTS.profiles[order.guest_type]
	var lines: PackedStringArray = ["ЗАКАЗ №%s · %s" % [order_id, order.size_name], guest.name, guest.line]
	for line: Dictionary in order.lines:
		lines.append("%s — %s %s" % [line.name, str(line.amount), line.unit])
	lines.append("Поджарка: %s" % ("обычная" if order.roast == &"normal" else "хрустящая"))
	lines.append("Цена: %.0f" % order.price)
	if order.state == "served":
		lines.append("Выдан · оценка %d · оплата %.0f" % [order.rating, order.price])
	else:
		lines.append("Отменён · оценка 0 · без оплаты" if order.state == "cancelled" else "Активный заказ")
	if not StringName(order.board_id).is_empty():
		lines.append("Доска %s" % String(order.board_id).trim_prefix("board_"))
	elif order.state == "active":
		lines.append("Блюдо готовится" if orders.has_dish(order_id) else "Ожидает свободную доску")
	_text.text = "\n".join(lines)
	_cancel_button.disabled = not _can_act() or order.state != "active"


func _cancel() -> void:
	if _can_act() and orders.cancel(order_id):
		_message.text = "Заказ отменён. Заготовку можно выбросить." if orders.has_dish(order_id) else "Заказ отменён."
		refresh()


func _build_assembly_cards() -> void:
	_assembly_cards = HBoxContainer.new()
	_assembly_cards.name = "AssemblyReceipts"
	_assembly_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_assembly_cards.add_theme_constant_override("separation", 12)
	add_child(_assembly_cards)
	_assembly_cards.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_assembly_cards.offset_left = -318.0
	_assembly_cards.offset_right = 198.0
	_assembly_cards.offset_top = 123.0
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.96, 0.89, 0.74)
	paper.set_corner_radius_all(4)
	paper.content_margin_left = 10.0
	paper.content_margin_right = 10.0
	paper.content_margin_top = 6.0
	paper.content_margin_bottom = 6.0
	for slot: int in range(_papers.size()):
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size.x = 252
		card.add_theme_stylebox_override("panel", paper)
		_assembly_cards.add_child(card)
		var printout := Label.new()
		printout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		printout.add_theme_font_size_override("font_size", 15)
		printout.add_theme_constant_override("line_spacing", -2)
		printout.add_theme_color_override("font_color", Color(0.16, 0.09, 0.06))
		card.add_child(printout)
		_assembly_printouts.append(printout)


func _update_assembly_visibility() -> void:
	_assembly_cards.visible = _rig.current_view == &"preparation" and not session.clock.paused \
		and session.phase != ShiftSession.Phase.REPORT and not is_open()


func _refresh_papers() -> void:
	var slot: int = 0
	var show_paper: bool = _rig.current_view != &"preparation"
	for order: Dictionary in orders.snapshots():
		if order.state != "active" or slot >= _papers.size():
			continue
		var board: StringName = order.board_id
		var status: String = "На доске %s" % String(board).trim_prefix("board_")
		if board.is_empty():
			status = "Готовится" if orders.has_dish(order.id) else "Ждёт доску"
		var header: String = "№%s  ·  %s" % [order.id, order.size_name]
		var items: PackedStringArray = []
		for line: Dictionary in order.lines:
			items.append("%s  %s" % [line.name, String.num(line.amount, 2)])
		var crust: String = "Корочка: %s" % ("обычная" if order.roast == &"normal" else "хрустящая")
		var price: String = "%.0f ₽" % order.price
		var lines: PackedStringArray = [header, status]
		lines.append_array(items)
		lines.append(crust)
		lines.append("Цена: " + price)
		_papers[slot].text = "\n".join(lines)
		_papers[slot].get_parent().visible = show_paper
		var compact: PackedStringArray = [header + "  ·  " + status]
		compact.append_array(items)
		compact.append(crust + "  ·  " + price)
		_assembly_printouts[slot].text = "\n".join(compact)
		_assembly_printouts[slot].get_parent().show()
		slot += 1
	for index: int in range(slot, _papers.size()):
		_papers[index].text = ""
		_papers[index].get_parent().hide()
		_assembly_printouts[index].text = ""
		_assembly_printouts[index].get_parent().hide()
	_update_assembly_visibility()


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
	var snapshots: Array[Dictionary] = orders.snapshots()
	var shown: Array[StringName] = []
	for order: Dictionary in snapshots:
		if order.state == "active" and shown.size() < QueueService.RULES.capacity: shown.append(order.id)
	for index: int in range(snapshots.size() - 1, -1, -1):
		if shown.size() >= QueueService.RULES.capacity: break
		if snapshots[index].id not in shown: shown.append(snapshots[index].id)
	for index: int in range(snapshots.size()):
		var order: Dictionary = snapshots[index]
		if not _summaries.has(order.id):
			var summary := Button.new()
			summary.name = "ReceiptButton" if index == 0 else "ReceiptButton" + String(order.id)
			summary.size = Vector2(115, 44)
			summary.add_theme_font_size_override("font_size", 18)
			var bar := ProgressBar.new()
			bar.name = "Patience"
			bar.step = 0.0
			bar.position = Vector2(0, 38)
			bar.size = Vector2(115, 6)
			bar.show_percentage = false
			bar.add_theme_font_size_override("font_size",1)
			for kind: String in ["background","fill"]:
				var style := StyleBoxFlat.new()
				style.bg_color = Color(0.13,0.19,0.21) if kind == "background" else Color(0.84,0.61,0.27)
				bar.add_theme_stylebox_override(kind,style)
			bar.size = Vector2(115,6)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			summary.add_child(bar)
			add_child(summary)
			move_child(summary, 0)
			bar.size = Vector2(115,6)
			summary.pressed.connect(open_receipt.bind(order.id))
			_summaries[order.id] = summary
		var button: Button = _summaries[order.id]
		button.visible = order.id in shown
		button.position = Vector2(24 + shown.find(order.id) * 120, 130)
