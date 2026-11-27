class_name ShiftController
extends Node3D

const MAIN_MENU_PATH: String = "res://game/ui/main_menu.tscn"
const TIMING: ShiftTimingDefinition = preload("res://data/balance/shift_timing.tres")

var tutorial_mode: bool = false
var session: ShiftSession
var inventory: InventoryService
var economy: EconomyService
var report: ReportPanel
var summary := ShiftSummary.new()
var audio: ShiftAudio
var phone: PhoneController
var guests: GuestQueueView
var queue: QueueService
var orders: OrderService
var receipt: OrderReceipt
var folding: FoldingController
var falls: FallController
var carry: CarryController
var preparation: PreparationController
var fulfillment: OrderFulfillmentService
var fulfillment_panel: DishPanel
var surface: SurfaceController
var grill: GrillController
var _owns_tree_pause: bool = false
var _previous_picking: bool = false
var shortcuts_visible: bool = false

@onready var _world: Node3D = $World
@onready var wall_clock: ShiftWallClock = $World/Kitchen/Room/WallClock
@onready var _status_label: Label = $Overlay/Margin/Controls/Status
@onready var _start_button: Button = $Overlay/Margin/Controls/StartShiftButton
@onready var _pause_button: Button = $Overlay/Margin/Controls/PauseButton
@onready var _menu_bar: PanelContainer = $Overlay/Margin
@onready var _shortcut_back: Button = $Overlay/Margin/Controls/BackButton
@onready var _shortcut_help: Button = $Overlay/Margin/Controls/HelpButton
@onready var _pause_screen: Control = $Overlay/PauseScreen
@onready var _camera_rig: KitchenCameraRig = $World/Kitchen/CameraRig
@onready var _return_to_overview: Button = $Overlay/Navigation/ReturnToOverview
@onready var _view_caption: Label = $Overlay/Navigation/ViewName
@onready var interaction: InteractionController = $Interaction
@onready var _help_screen: Control = $Overlay/HelpScreen


func _ready() -> void:
	SoundSettings.apply(SoundSettings.load_volume())
	KitchenSolids.apply($World/Kitchen)
	_previous_picking = get_viewport().physics_object_picking
	# Весь ввод мира проходит через InteractionController, без второго
	# обработчика object picking на каждой Area3D.
	get_viewport().physics_object_picking = false
	_camera_rig.view_changed.connect(_on_view_changed)
	_return_to_overview.pressed.connect(func() -> void:
		interaction.clear_selection()
		_on_view_requested(&"overview"))
	interaction.view_requested.connect(_on_view_requested)
	interaction.selection_changed.connect(_refresh_view_caption)
	_on_view_changed()
	var errors: PackedStringArray = TIMING.validation_errors()
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	errors.append_array(loaded.errors)
	if errors.is_empty():
		economy = EconomyService.new()
		var supplies: InventoryService.SetupResult = InventoryService.create(loaded.catalog, economy)
		errors.append_array(supplies.errors)
		inventory = supplies.inventory
	if not errors.is_empty():
		push_error("Некорректные параметры смены: %s" % "; ".join(errors))
		_status_label.text = "Не удалось открыть смену"
		_status_label.show()
		_start_button.disabled = true
		_pause_button.disabled = true
		return
	interaction.configure(_camera_rig.camera, loaded.catalog)
	_camera_rig.interaction = interaction
	var hover_outline := KitchenHoverOutline.new()
	hover_outline.name = "KitchenHoverOutline"
	add_child(hover_outline)
	hover_outline.configure(interaction, _camera_rig)
	session = ShiftSession.new(TIMING)
	session.phase_changed.connect(_on_phase_changed)
	session.pause_changed.connect(_on_pause_changed)
	session.simulation_advanced.connect(_on_simulation_advanced)
	if tutorial_mode: session.begin_tutorial()
	else: session.prepare_shift()
	orders = OrderService.new()
	# Детерминированные заказы сохранены только для прежних сценарных фикстур.
	if tutorial_mode:
		orders.create_order(&"1", loaded.catalog, &"medium", [&"plain_lavash", &"chicken", &"cucumber", &"basic_sauce"])
	elif "--fixture-orders" in OS.get_cmdline_user_args():
		# Два фиксированных заказа T22; случайный генератор относится к T23.
		if not orders.create_order(&"1", loaded.catalog, &"medium", [&"chicken", &"plain_lavash", &"cucumber", &"carrot", &"basic_sauce"]):
			push_error(orders.last_error)
			return
		if not orders.create_order(&"2", loaded.catalog, &"large", [&"beef", &"cheese_lavash", &"pickled_cucumber", &"fries", &"garlic_sauce"], &"crispy"):
			push_error(orders.last_error)
			return
	else:
		queue = QueueService.new(orders, OrderGenerator.new(loaded.catalog, orders, inventory, randi()))
	receipt = OrderReceipt.new()
	receipt.name = "OrderReceipt"
	$Overlay.add_child(receipt)
	receipt.configure(orders, session, get_node("World/Kitchen/Stations/Receipts"))
	receipt.modal_changed.connect(_sync_interaction_state)
	orders.changed.connect(_refresh_order_boards)
	var preparation_model := PreparationService.new(orders, inventory, loaded.catalog)
	fulfillment = OrderFulfillmentService.new(orders, preparation_model, economy, loaded.catalog)
	fulfillment.ignore_wait_time = tutorial_mode
	interaction.world_pressed.connect(func(target: KitchenFocusArea, point: Vector3) -> void:
		if target.station_id == &"receipts" and fulfillment.held_order.is_empty():
			receipt.open_at(point))
	preparation = PreparationController.new()
	preparation.name = "Preparation"
	add_child(preparation)
	preparation.configure(self, preparation_model)
	fulfillment_panel = DishPanel.new()
	fulfillment_panel.name = "DishPanel"
	$Overlay.add_child(fulfillment_panel)
	fulfillment_panel.configure(self)
	fulfillment_panel.modal_changed.connect(_sync_interaction_state)
	session.simulation_advanced.connect(_on_fulfillment_advanced)
	folding = FoldingController.new()
	folding.name = "Folding"
	add_child(folding)
	folding.configure(self)
	falls = FallController.new()
	falls.name = "Falls"
	add_child(falls)
	falls.configure(self)
	carry = CarryController.new()
	carry.name = "Carry"
	add_child(carry)
	carry.configure(self)
	grill = GrillController.new()
	add_child(grill)
	grill.configure(self)
	surface = SurfaceController.new()
	add_child(surface)
	surface.configure(self)
	guests = GuestQueueView.new()
	guests.name = "Guests"
	$World.add_child(guests)
	phone = PhoneController.new()
	add_child(phone)
	phone.configure(self)
	guests.configure(self)
	fulfillment.dish_served.connect(func(_id: StringName) -> void: guests.refresh())
	report = ReportPanel.new()
	report.name = "ReportPanel"
	$Overlay.add_child(report)
	report.configure(self)
	audio = ShiftAudio.new()
	add_child(audio)
	audio.configure(self)
	_refresh_order_boards()
	_sync_interaction_state()
	var station_labels := preload("res://game/ui/kitchen_station_labels.gd").new()
	station_labels.name = "StationLabels"
	$Overlay.add_child(station_labels)
	$Overlay.move_child(station_labels, 0)
	station_labels.configure(self)


func _process(delta: float) -> void:
	if session != null:
		session.advance(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and (event.keycode == KEY_M or event.physical_keycode == KEY_M) and event.pressed and not event.echo:
		if session != null and not session.clock.paused and not interaction._ui_blocked and session.phase != ShiftSession.Phase.REPORT:
			set_shortcuts_visible(not shortcuts_visible)
			get_viewport().set_input_as_handled()


func set_shortcuts_visible(enabled: bool) -> void:
	shortcuts_visible = enabled
	receipt.shortcuts_visible = enabled
	fulfillment_panel.shortcuts_visible = enabled
	_sync_interaction_state()
	if phone != null:
		phone.refresh()


func _exit_tree() -> void:
	get_viewport().physics_object_picking = _previous_picking
	if _owns_tree_pause:
		get_tree().paused = false


func _on_start_shift_pressed() -> void:
	if session != null:
		session.start_shift()


func _on_pause_pressed() -> void:
	if session != null:
		session.pause()


func _on_resume_pressed() -> void:
	if session != null:
		session.resume()


func _on_phase_changed(_phase: ShiftSession.Phase) -> void:
	if _phase == ShiftSession.Phase.REPORT and fulfillment != null:
		_help_screen.hide()
		summary.capture(orders, economy, fulfillment, preparation.model)
		if report != null: report.show_result()
	if queue != null and _phase == ShiftSession.Phase.SHIFT:
		queue.start()
		guests.refresh()
		receipt.refresh()
		fulfillment_panel.refresh()
	if fulfillment_panel != null:
		if _phase == ShiftSession.Phase.REPORT:
			fulfillment_panel.close_panel()
		fulfillment_panel.refresh()
	if receipt != null:
		if _phase == ShiftSession.Phase.REPORT:
			receipt.close_receipt()
		receipt.refresh()
	var labels: Dictionary = {
		ShiftSession.Phase.MENU: "Главное меню",
		ShiftSession.Phase.TUTORIAL: "Обучение",
		ShiftSession.Phase.READY: "Подготовка к смене",
		ShiftSession.Phase.SHIFT: "Смена идёт",
		ShiftSession.Phase.CLOSING: "Приём новых гостей закрыт",
		ShiftSession.Phase.REPORT: "Смена завершена",
	}
	_status_label.text = labels[session.phase]
	_start_button.visible = session.phase == ShiftSession.Phase.READY
	_pause_button.visible = session.can_pause
	_update_clock()
	_sync_tree_pause()
	_sync_interaction_state()


func _on_simulation_advanced(_delta: float, _elapsed: float) -> void:
	_update_clock()


func _on_fulfillment_advanced(delta: float, elapsed: float) -> void:
	fulfillment.advance(delta, elapsed)
	if queue != null:
		queue.advance(elapsed, guests.blocks_admission())
	guests.refresh()
	receipt.refresh()
	preparation.sync_views()
	fulfillment_panel.refresh()
	_sync_modal_layers()


func _on_pause_changed(paused: bool) -> void:
	if fulfillment_panel != null:
		if paused:
			fulfillment_panel.close_panel()
		fulfillment_panel.refresh()
	if receipt != null:
		if paused:
			receipt.close_receipt()
		receipt.refresh()
	_world.visible = not paused
	_pause_screen.visible = paused
	_sync_tree_pause()
	_sync_interaction_state()


func _on_help_pressed() -> void:
	get_viewport().set_input_as_handled()
	_help_screen.show()
	_sync_interaction_state()


func _on_help_closed() -> void:
	get_viewport().set_input_as_handled()
	interaction.cancel_gesture()
	_help_screen.hide()
	_sync_interaction_state()


func _sync_interaction_state() -> void:
	if receipt != null: receipt.refresh()
	if fulfillment_panel != null: fulfillment_panel.refresh()
	_sync_modal_layers()
	if grill != null:
		grill.refresh()
	interaction.set_enabled(session != null and not session.clock.paused and session.phase != ShiftSession.Phase.REPORT)
	interaction.set_ui_blocked(_help_screen.visible or (receipt != null and receipt.is_open()) or (fulfillment_panel != null and fulfillment_panel.is_open()))
	_update_view_navigation()
	if preparation != null:
		preparation.refresh()


func _refresh_order_boards() -> void:
	for number: int in [1, 2]:
		var id: StringName = orders.board_order(StringName("board_%d" % number))
		var label: Label3D = get_node("World/Kitchen/Stations/Board%d/Label" % number)
		label.text = "Доска %d" % number
		if not id.is_empty():
			var order: Dictionary = orders.snapshot(id)
			label.text += "\nЗаказ №%s%s" % [id, " · отменена" if order.state == "cancelled" else ""]


func _on_view_requested(view_id: StringName) -> void:
	if session != null and (session.clock.paused or session.phase == ShiftSession.Phase.REPORT):
		return
	_camera_rig.select_view(view_id)


func _on_view_changed(_view_id: StringName = &"") -> void:
	_refresh_view_caption()
	_update_view_navigation()


func _refresh_view_caption() -> void:
	if fulfillment != null and not fulfillment.held_order.is_empty():
		_view_caption.text = "№%s в руках · нажмите на свободную доску, гриль или поднос" % fulfillment.held_order
		if not fulfillment.last_error.is_empty():
			_view_caption.text = "%s · №%s остаётся в руках" % [fulfillment.last_error, fulfillment.held_order]
		return
	var names: Dictionary = {
		InteractionController.ToolMode.INSPECT: "Осмотр",
		InteractionController.ToolMode.SCOOP: "Продукт",
		InteractionController.ToolMode.SAUCE: "Соус",
		InteractionController.ToolMode.LAVASH: "Лаваш",
		InteractionController.ToolMode.SPATULA: "Лопатка",
		InteractionController.ToolMode.CARRY: "Перенос",
		InteractionController.ToolMode.FOLD: "Сворачивание",
	}
	var ingredient: IngredientDefinition = interaction.selected_ingredient()
	var tool_name: String = ingredient.display_name if ingredient != null else names[interaction.tool_mode]
	_view_caption.text = "%s · %s" % [_camera_rig.view_name(_camera_rig.current_view), tool_name]


func _update_view_navigation() -> void:
	var blocked: bool = session == null or session.clock.paused or session.phase == ShiftSession.Phase.REPORT or interaction._ui_blocked
	_return_to_overview.visible = not blocked and _camera_rig.current_view != &"overview"
	_camera_rig.set_cursor_look_enabled(not blocked)


func _sync_tree_pause() -> void:
	var should_pause: bool = session.clock.paused or session.phase == ShiftSession.Phase.REPORT
	if should_pause:
		_owns_tree_pause = true
		get_tree().paused = true
	elif _owns_tree_pause:
		get_tree().paused = false
		_owns_tree_pause = false


func _update_clock() -> void:
	wall_clock.set_progress(session.shift_elapsed_seconds / session.duration_seconds)


func _on_back_pressed() -> void:
	if session != null:
		session.return_to_menu()
	var error: Error = get_tree().change_scene_to_file(MAIN_MENU_PATH)
	if error != OK:
		push_error("Не удалось открыть главное меню: %s" % error_string(error))

func _sync_modal_layers() -> void:
	if session == null: return
	var receipt_open: bool = receipt != null and receipt.is_open()
	var dish_open: bool = fulfillment_panel != null and fulfillment_panel.is_open()
	var blocked: bool = receipt_open or dish_open or _help_screen.visible or session.clock.paused or session.phase == ShiftSession.Phase.REPORT
	var expanded: bool = shortcuts_visible and not blocked
	_menu_bar.visible = not blocked and session.phase != ShiftSession.Phase.MENU
	_menu_bar.offset_right = 460.0 if expanded else 210.0
	_shortcut_back.visible = expanded
	_shortcut_help.visible = expanded
	_help_screen.z_index = 20
	for modal: Control in [receipt, fulfillment_panel, _help_screen]:
		if modal != null and ((modal == _help_screen and _help_screen.visible) or (modal != _help_screen and modal.is_open())):
			$Overlay.move_child(modal,-1)
	if receipt != null:
		receipt.z_index = 10 if receipt_open else 0
		for button: Button in receipt._summaries.values(): button.visible = button.visible and not blocked
	if fulfillment_panel != null:
		fulfillment_panel.z_index = 10 if dish_open else 0
		for button: Button in fulfillment_panel._summaries.values(): button.visible = button.visible and not blocked
