class_name DishPanel
extends Control

signal modal_changed

var _shift: ShiftController
var _summaries: Dictionary[StringName, Button] = {}
var order_id: StringName = &"1"
var _numbers: HBoxContainer
var _instructions: Label
var _title: Label
var _modal: ColorRect
var _status: Label
var _feedback: Label
var _message: Label
var _buttons: Dictionary[StringName, Button] = {}


func configure(shift: ShiftController) -> void:
	_shift = shift
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_summaries()
	_modal = ColorRect.new()
	_modal.name = "Modal"
	_modal.color = InterfaceStyle.SCRIM
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := InterfaceStyle.centered_card(_modal)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 760
	content.add_theme_constant_override("separation", 12)
	center.add_child(content)
	_numbers = HBoxContainer.new()
	_numbers.name = "OrderNumbers"
	content.add_child(_numbers)
	_shift.interaction.world_pressed.connect(func(target: KitchenFocusArea, _point: Vector3) -> void:
		if target.station_id == &"cash_register" and _shift.fulfillment.held_order.is_empty():
			_open_register())
	_title = _label(content, "", 26)
	_title.theme_type_variation = &"UiHeading"
	_instructions = _label(content, "Сгибы: нажимайте кнопку шага или подсвеченный край.\nПеренос: нажмите на блюдо, затем на свободное рабочее место.\nРазворачивать можно на доске до нагрева.", 17)
	_instructions.theme_type_variation = &"UiMuted"
	_status = _label(content, "", 20)
	var first_row := HBoxContainer.new()
	content.add_child(first_row)
	_add_action(first_row, &"Fold", "Свернуть на доске")
	_add_action(first_row, &"Unfold", "Развернуть")
	var second_row := HBoxContainer.new()
	content.add_child(second_row)
	_add_action(second_row, &"Serve", "Выдать с подноса")
	var close_button := Button.new()
	close_button.name = "Close"
	close_button.text = "Закрыть"
	close_button.custom_minimum_size = Vector2(245, 44)
	close_button.add_theme_font_size_override("font_size", 18)
	second_row.add_child(close_button)
	close_button.pressed.connect(close_panel)
	_message = _label(content, "", 18)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 170)
	content.add_child(scroll)
	_feedback = _label(scroll, "", 18)
	_feedback.name = "Feedback"
	_feedback.custom_minimum_size.x = 740
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	close_panel()
	refresh()


func is_open() -> bool:
	return _modal != null and _modal.visible


func open_panel(id: StringName = &"1") -> void:
	if _shift.orders.snapshot(id).is_empty():
		return
	_show_order(id)


func _open_register() -> void:
	_show_order(&"")


func _show_order(id: StringName) -> void:
	if not _can_open():
		return
	get_viewport().set_input_as_handled()
	order_id = id
	_message.text = ""
	_modal.show()
	refresh()
	modal_changed.emit()


func close_panel() -> void:
	get_viewport().set_input_as_handled()
	_modal.hide()
	_feedback.text = ""
	_message.text = ""
	modal_changed.emit()


func refresh() -> void:
	_sync_summaries()
	for id: StringName in _summaries:
		_summaries[id].disabled = not _can_open()
		_summaries[id].text = ("Отзыв №%s" if not _shift.fulfillment.result(id).is_empty() else "Блюдо №%s") % id
	if not is_open():
		return
	if order_id.is_empty():
		for order: Dictionary in _shift.orders.snapshots():
			if order.state == "active":
				order_id = order.id
				break
	_instructions.visible = not order_id.is_empty()
	if order_id.is_empty():
		_title.text = "Касса"
		_status.text = "Нет открытых заказов."
		_feedback.text = ""
		for button: Button in _buttons.values():
			button.disabled = true
			button.hide()
		return
	for button: Button in _buttons.values():
		button.show()
	_title.text = "Блюдо №%s" % order_id
	var feedback: Dictionary = _shift.fulfillment.result(order_id)
	var dish: Dictionary = _shift.fulfillment.dish(order_id)
	var order: Dictionary = _shift.orders.snapshot(order_id)
	var text: String = "Доска выбирается автоматически. Соберите блюдо на назначенной доске."
	if not dish.is_empty():
		var states: Dictionary = {DishModel.Readiness.ASSEMBLING: "Сборка", DishModel.Readiness.FOLDED: "Свёрнуто", DishModel.Readiness.COOKED: "Готово", DishModel.Readiness.BURNT: "Подгорело"}
		var locations: Dictionary = {&"board_1": "Доска 1", &"board_2": "Доска 2", &"grill_1": "Гриль 1", &"grill_2": "Гриль 2", &"delivery_1": "Выдача 1", &"delivery_2": "Выдача 2", &"held": "В руках", &"falling": "Падает", &"floor": "На полу"}
		text = "%s · %s" % [locations[dish.location_id], states[dish.readiness]]
	if not dish.is_empty() and dish.cooling_started:
		text += " · после снятия %.1f с" % dish.seconds_since_removed
	if order.state == "cancelled":
		text = "Заказ отменён · оценка 0 · без оплаты"
	elif order.state == "served":
		text = "Заказ выдан · оценка %d / 100 · оплата %.0f" % [order.rating, order.price]
	_status.text = text + "\nВыручка %.2f · расходы %.2f · прибыль %.2f" % [_shift.economy.revenue, _shift.economy.expenses, _shift.economy.profit]
	var can_act: bool = _can_act() and order.state == "active" and not dish.is_empty()
	_buttons[&"Fold"].disabled = not can_act or dish.location_id not in [&"board_1", &"board_2"] or dish.readiness != DishModel.Readiness.ASSEMBLING
	_buttons[&"Unfold"].disabled = not can_act or dish.heat_seconds > 0.0 or dish.fold_remaining > 0.0 or (dish.fold_step == 0 and dish.readiness != DishModel.Readiness.FOLDED) or dish.location_id not in [&"board_1", &"board_2"]
	_buttons[&"Serve"].disabled = not can_act or dish.location_id not in [&"delivery_1", &"delivery_2"] or dish.readiness == DishModel.Readiness.BURNT
	_feedback.text = ""
	if not feedback.is_empty():
		var lines: PackedStringArray = ["Довольство: %d / 100" % feedback.score]
		if feedback.reasons.is_empty():
			lines.append("Ошибок не обнаружено.")
		for reason: Dictionary in feedback.reasons:
			lines.append(InterfaceStyle.format_reason(reason))
			for detail: Dictionary in reason.get("details", []):
				lines.append("  %s: нужно %s, фактически %s" % [_shift.fulfillment.ingredient_name(detail.ingredient_id), String.num(detail.expected_amount, 1).replace(".", ","), String.num(detail.actual_amount, 1).replace(".", ",")])
		_feedback.text = "\n".join(lines)


func _action(id: StringName) -> void:
	if not _can_act():
		return
	get_viewport().set_input_as_handled()
	var applied: bool = false
	match id:
		&"Fold":
			var dish: Dictionary = _shift.fulfillment.dish(order_id)
			if dish.is_empty():
				return
			close_panel()
			_shift.folding.begin(dish.location_id)
			return
		&"Unfold": applied = _shift.fulfillment.unfold(order_id)
		&"Serve": applied = _shift.fulfillment.serve(order_id)
	_message.text = "Действие выполнено." if applied else _shift.fulfillment.last_error
	_shift.preparation.sync_views()
	_shift._refresh_order_boards()
	_shift.receipt.refresh()
	refresh()


func _can_open() -> bool:
	return _shift.session != null and not _shift.session.clock.paused and _shift.session.phase in [ShiftSession.Phase.READY, ShiftSession.Phase.TUTORIAL, ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING]


func _can_act() -> bool:
	return _can_open() and _shift.session.phase != ShiftSession.Phase.READY


func _add_action(parent: Node, id: StringName, text: String) -> void:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size = Vector2(245, 44)
	button.add_theme_font_size_override("font_size", 18)
	if id == &"Serve":
		button.theme_type_variation = &"PrimaryAction"
	parent.add_child(button)
	button.pressed.connect(_action.bind(id))
	_buttons[id] = button


func _label(parent: Node, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _sync_summaries() -> void:
	var snapshots: Array[Dictionary] = _shift.orders.snapshots()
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
			summary.name = "DishButton" if index == 0 else "DishButton" + String(order.id)
			summary.size = Vector2(115, 44)
			summary.add_theme_font_size_override("font_size", 18)
			add_child(summary)
			move_child(summary, 0)
			summary.pressed.connect(open_panel.bind(order.id))
			_summaries[order.id] = summary
		if _numbers != null and not _numbers.has_node("Number" + String(order.id)):
			var number := Button.new()
			number.name = "Number" + String(order.id)
			number.text = "№" + String(order.id)
			number.custom_minimum_size = Vector2(70, 40)
			_numbers.add_child(number)
			number.pressed.connect(open_panel.bind(order.id))
		if _numbers != null: _numbers.get_node("Number" + String(order.id)).visible = order.state == "active"
		var button: Button = _summaries[order.id]
		button.visible = order.id in shown
		button.position = Vector2(24 + shown.find(order.id) * 120, 186)
