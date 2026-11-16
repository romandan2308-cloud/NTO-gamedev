class_name FirstOrderPanel
extends Control

signal modal_changed

var _shift: ShiftController
var _summary: Button
var _modal: ColorRect
var _status: Label
var _feedback: Label
var _message: Label
var _buttons: Dictionary[StringName, Button] = {}


func configure(shift: ShiftController) -> void:
	_shift = shift
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_summary = Button.new()
	_summary.name = "DishButton"
	_summary.text = "Блюдо №1"
	_summary.position = Vector2(24, 186)
	_summary.size = Vector2(235, 44)
	_summary.add_theme_font_size_override("font_size", 20)
	add_child(_summary)
	_summary.pressed.connect(open_panel)
	_modal = ColorRect.new()
	_modal.name = "Modal"
	_modal.color = Color(0.02, 0.03, 0.04, 0.98)
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 760
	content.add_theme_constant_override("separation", 12)
	center.add_child(content)
	_label(content, "Блюдо №1 · первый заказ", 26)
	_label(content, "Сверните края лаваша: левый, правый, нижний, скручивание.\nРазворачивать можно на доске до нагрева.", 17)
	_status = _label(content, "", 20)
	var first_row := HBoxContainer.new()
	content.add_child(first_row)
	_add_action(first_row, &"Fold", "Свернуть на доске")
	_add_action(first_row, &"Unfold", "Развернуть")
	_add_action(first_row, &"Grill", "Временно: на гриль")
	_add_action(first_row, &"Delivery", "Временно: на выдачу")
	var second_row := HBoxContainer.new()
	content.add_child(second_row)
	_add_action(second_row, &"Serve", "Выдать заказ №1")
	_add_action(second_row, &"Discard", "Временно: выбросить")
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


func open_panel() -> void:
	if not _can_open():
		return
	get_viewport().set_input_as_handled()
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
	_summary.disabled = not _can_open()
	var feedback: Dictionary = _shift.fulfillment.result(&"1")
	_summary.text = "Отзыв №1" if not feedback.is_empty() else "Блюдо №1"
	if not is_open():
		return
	var dish: Dictionary = _shift.fulfillment.dish(&"1")
	var order: Dictionary = _shift.orders.snapshot(&"1")
	var text: String = "Привяжите заказ через чек и соберите блюдо."
	if not dish.is_empty():
		var states: Dictionary = {DishModel.Readiness.ASSEMBLING: "Сборка", DishModel.Readiness.FOLDED: "Свёрнуто", DishModel.Readiness.COOKED: "Готово", DishModel.Readiness.BURNT: "Подгорело"}
		var locations: Dictionary = {&"board_1": "Доска 1", &"board_2": "Доска 2", &"grill_1": "Гриль 1", &"delivery_1": "Выдача 1"}
		text = "%s · %s · нагрев %.1f / %.0f с" % [locations[dish.location_id], states[dish.readiness], dish.heat_seconds, dish.required_heat_seconds]
	if order.state == "cancelled":
		text = "Заказ отменён · оценка 0 · без оплаты"
	elif order.state == "served":
		text = "Заказ выдан · оценка %d / 100 · оплата %.0f" % [order.rating, order.price]
	_status.text = text + "\nВыручка %.2f · расходы %.2f · прибыль %.2f" % [_shift.economy.revenue, _shift.economy.expenses, _shift.economy.profit]
	var can_act: bool = _can_act() and order.state == "active" and not dish.is_empty()
	_buttons[&"Fold"].disabled = not can_act or dish.readiness != DishModel.Readiness.ASSEMBLING
	_buttons[&"Unfold"].disabled = not can_act or dish.heat_seconds > 0.0 or dish.fold_remaining > 0.0 or (dish.fold_step == 0 and dish.readiness != DishModel.Readiness.FOLDED) or dish.location_id not in [&"board_1", &"board_2"]
	_buttons[&"Grill"].disabled = not can_act or dish.readiness != DishModel.Readiness.FOLDED or dish.location_id == &"grill_1"
	_buttons[&"Delivery"].disabled = not can_act or dish.location_id != &"grill_1" or dish.readiness == DishModel.Readiness.BURNT
	_buttons[&"Serve"].disabled = not can_act or dish.location_id != &"delivery_1"
	_buttons[&"Discard"].disabled = not _can_act() or dish.is_empty()
	_feedback.text = ""
	if not feedback.is_empty():
		var lines: PackedStringArray = ["Довольство: %d / 100" % feedback.score]
		if feedback.reasons.is_empty():
			lines.append("Ошибок не обнаружено.")
		for reason: Dictionary in feedback.reasons:
			lines.append("%s: −%s" % [reason.text, str(reason.penalty)])
			for detail: Dictionary in reason.get("details", []):
				lines.append("  %s: нужно %s, фактически %s" % [_shift.fulfillment.ingredient_name(detail.ingredient_id), str(detail.expected_amount), str(detail.actual_amount)])
		_feedback.text = "\n".join(lines)


func _action(id: StringName) -> void:
	if not _can_act():
		return
	get_viewport().set_input_as_handled()
	var applied: bool = false
	match id:
		&"Fold":
			close_panel()
			_shift.interaction.select_tool(InteractionController.ToolMode.FOLD)
			_shift.folding.refresh()
			return
		&"Unfold": applied = _shift.fulfillment.unfold(&"1")
		&"Grill": applied = _shift.fulfillment.move_to_grill(&"1")
		&"Delivery": applied = _shift.fulfillment.move_to_delivery(&"1")
		&"Serve": applied = _shift.fulfillment.serve(&"1")
		&"Discard": applied = _shift.fulfillment.discard(&"1")
	_message.text = "Действие выполнено." if applied else _shift.fulfillment.last_error
	_shift.preparation.sync_views()
	_shift._refresh_order_boards()
	_shift.receipt.refresh()
	refresh()


func _can_open() -> bool:
	return _shift.session != null and not _shift.session.clock.paused and _shift.session.phase in [ShiftSession.Phase.READY, ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING]


func _can_act() -> bool:
	return _can_open() and _shift.session.phase != ShiftSession.Phase.READY


func _add_action(parent: Node, id: StringName, text: String) -> void:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size = Vector2(245, 44)
	button.add_theme_font_size_override("font_size", 18)
	parent.add_child(button)
	button.pressed.connect(_action.bind(id))
	_buttons[id] = button


func _label(parent: Node, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
