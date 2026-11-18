class_name OrderReceipt
extends Control

signal modal_changed
signal binding_changed

var orders: OrderService
var session: ShiftSession
var order_id: StringName = &"1"
var _panel: ColorRect
var _text: Label
var _summaries: Dictionary[StringName, Button] = {}
var _message: Label
var _actions: Array[Button] = []


func configure(model: OrderService, shift_session: ShiftSession) -> void:
	orders = model
	session = shift_session
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_summaries()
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
	for board: int in [1, 2]:
		var button: Button = _button(box, "Board%d" % board, "Привязать к доске %d" % board)
		button.pressed.connect(_bind.bind(StringName("board_%d" % board)))
		_actions.append(button)
	var cancel_button: Button = _button(box, "Cancel", "Отменить заказ")
	cancel_button.pressed.connect(_cancel)
	_actions.append(cancel_button)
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
	# Состав отсутствует даже в скрытом тексте и в подсказке кнопки.
	_text.text = ""
	_message.text = ""
	modal_changed.emit()


func refresh() -> void:
	_sync_summaries()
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
		lines.append("Доска %s · заготовка №%s" % [String(order.board_id).trim_prefix("board_"), order_id])
	_text.text = "\n".join(lines)
	for button: Button in _actions:
		button.disabled = not _can_act() or order.state != "active"


func _bind(board: StringName) -> void:
	if not _can_act():
		return
	if not orders.bind_board(order_id, board):
		_message.text = orders.last_error
	else:
		_message.text = "Заказ закреплён за доской."
		binding_changed.emit()
	refresh()


func _cancel() -> void:
	if _can_act() and orders.cancel(order_id):
		_message.text = "Заготовка остаётся на доске. Возврата продуктов нет."
		binding_changed.emit()
		refresh()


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
		if order.state == "active": shown.append(order.id)
	for index: int in range(snapshots.size() - 1, -1, -1):
		if shown.size() >= 4: break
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
