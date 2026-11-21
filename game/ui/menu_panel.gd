class_name MenuPanel
extends Control

signal modal_changed
var _shift: ShiftController
var _modal: ColorRect
var _checks: Dictionary[StringName, CheckButton] = {}


func configure(shift: ShiftController) -> void:
	_shift = shift
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var open := Button.new()
	open.name = "MenuButton"
	open.text = "Меню продуктов"
	open.position = Vector2(24, 294)
	open.size = Vector2(235, 44)
	add_child(open)
	_modal = ColorRect.new()
	_modal.name = "Modal"
	_modal.color = InterfaceStyle.SCRIM
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := InterfaceStyle.centered_card(_modal)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 650
	center.add_child(box)
	var title := Label.new()
	title.text = "Меню продуктов"
	title.theme_type_variation = &"UiHeading"
	title.add_theme_font_size_override("font_size", 27)
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Изменения действуют для новых гостей"
	hint.theme_type_variation = &"UiMuted"
	hint.add_theme_font_size_override("font_size", 16)
	box.add_child(hint)
	for ingredient: IngredientDefinition in GameDataCatalog.load_checked().catalog.ingredients:
		var check := CheckButton.new()
		check.name = String(ingredient.id)
		check.text = ingredient.display_name
		check.set_pressed_no_signal(_shift.menu.enabled(ingredient.id))
		check.disabled = ingredient.id in [&"plain_lavash", &"mystery_filling"]
		check.theme_type_variation = &"MenuIncludedFixed" if check.disabled else &"MenuIngredient"
		box.add_child(check)
		_checks[ingredient.id] = check
		check.toggled.connect(func(value: bool) -> void: _shift.menu.set_enabled(ingredient.id, value))
	var generate := Button.new()
	generate.name = "Generate"
	generate.visible = not _shift.tutorial_mode and "--fixture-orders" in OS.get_cmdline_user_args()
	generate.text = "Создать следующий чек"
	box.add_child(generate)
	generate.pressed.connect(func() -> void:
		if _shift.session.phase in [ShiftSession.Phase.READY, ShiftSession.Phase.SHIFT] and not _shift.session.clock.paused:
			_shift.generator.generate()
			_shift.receipt.refresh()
			_shift.fulfillment_panel.refresh())
	var close := Button.new()
	close.name = "Close"
	close.text = "Закрыть"
	close.theme_type_variation = &"PrimaryAction"
	box.add_child(close)
	close.pressed.connect(close_panel)
	open.pressed.connect(func() -> void:
		if not _shift.session.clock.paused and _shift.session.phase != ShiftSession.Phase.REPORT:
			get_viewport().set_input_as_handled()
			_modal.show()
			modal_changed.emit())
	close_panel()


func is_open() -> bool:
	return _modal != null and _modal.visible


func close_panel() -> void:
	get_viewport().set_input_as_handled()
	_modal.hide()
	modal_changed.emit()
