class_name PreparationController
extends Node

var model: PreparationService
var _shift: ShiftController
var _boards: Dictionary[StringName, KitchenFocusArea] = {}
var _views: Dictionary[StringName, DraftView] = {}
var _painting_board: StringName = &""
var _step: int = 0
var _spatula_source := Vector2(-1, -1)
var _remove_mode: bool = false
var _cleaning_gesture: bool = false
var _hud: PanelContainer
var _progress: ProgressBar
var _readout: Label
var _message: String = "Начните смену и привяжите заказ через чек."


func configure(shift: ShiftController, preparation: PreparationService) -> void:
	_shift = shift
	model = preparation
	for number: int in [1, 2]:
		var id: StringName = StringName("board_%d" % number)
		_boards[id] = shift.get_node("World/Kitchen/Stations/Board%d" % number)
	var held_host := Node3D.new()
	held_host.name = "CarriedDish"
	shift.get_node("World").add_child(held_host)
	_hud = PanelContainer.new()
	_hud.name = "PreparationStatus"
	_hud.position = Vector2(900, 130)
	_hud.custom_minimum_size = Vector2(356, 0)
	_hud.add_theme_stylebox_override("panel", shift.get_node("Overlay/Margin").get_theme_stylebox("panel"))
	_readout = Label.new()
	_readout.name = "Readout"
	_readout.custom_minimum_size.x = 324
	_readout.add_theme_font_size_override("font_size", 17)
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tools := VBoxContainer.new()
	tools.name = "Tools"
	tools.add_child(_readout)
	_progress = ProgressBar.new()
	_progress.name = "PortionProgress"
	_progress.custom_minimum_size.y = 18
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.add_child(_progress)
	var spatula := Button.new()
	spatula.name = "Spatula"
	spatula.text = "Лопатка"
	spatula.custom_minimum_size.y = 40
	spatula.pressed.connect(func() -> void:
		_shift.interaction.select_tool(InteractionController.ToolMode.SPATULA)
		_message = "Грязь: удерживайте ЛКМ над пятном, затем нажмите на мусор. Начинку в лаваше можно разровнять."
		refresh())
	tools.add_child(spatula)
	var carry := Button.new()
	carry.name = "Carry"
	carry.text = "Перенос"
	carry.custom_minimum_size.y = 40
	carry.pressed.connect(func() -> void:
		_shift.interaction.select_tool(InteractionController.ToolMode.CARRY)
		sync_views())
	tools.add_child(carry)
	var fold := Button.new()
	fold.name = "FoldTool"
	fold.text = "Свернуть шаурму"
	fold.custom_minimum_size.y = 40
	fold.pressed.connect(func() -> void:
		_shift.interaction.select_tool(InteractionController.ToolMode.FOLD)
		_message = "Нажимайте подсвеченный край лаваша по порядку."
		refresh())
	tools.add_child(fold)
	var remove := CheckButton.new()
	remove.name = "RemoveMode"
	remove.text = "Начинку из лаваша в отходы"
	remove.toggled.connect(func(enabled: bool) -> void:
		_remove_mode = enabled
		_shift.interaction.cancel_gesture()
		_shift.interaction.select_tool(InteractionController.ToolMode.SPATULA))
	tools.add_child(remove)
	_hud.add_child(tools)
	shift.get_node("Overlay").add_child(_hud)
	shift.interaction.world_pressed.connect(_on_world_pressed)
	shift.interaction.world_released.connect(func(_target: KitchenFocusArea, _position: Vector3) -> void: _stop_painting())
	shift.interaction.gesture_cancelled.connect(_stop_painting)
	shift.interaction.selection_changed.connect(sync_views)
	shift.get_node("World/Kitchen/CameraRig").view_changed.connect(func(_view: StringName) -> void: refresh())
	shift.session.simulation_advanced.connect(_advance)
	refresh()


func refresh() -> void:
	if _hud == null:
		return
	_hud.position = Vector2(460, 130) if _shift.get_node("World/Kitchen/CameraRig").current_view == &"cleaning" else Vector2(900, 130)
	_hud.visible = _shift.get_node("World/Kitchen/CameraRig").current_view in [&"preparation", &"cleaning"] and _shift.session.phase in [ShiftSession.Phase.TUTORIAL, ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING] and not _shift.session.clock.paused and not (_shift.receipt != null and _shift.receipt.is_open()) and not (_shift.get_node("Overlay/HelpScreen") as Control).visible
	if (_shift.fulfillment_panel != null and _shift.fulfillment_panel.is_open()) or not _shift.fulfillment.held_order.is_empty():
		_hud.hide()
	_progress.visible = _shift.tutorial_mode and model.can_apply(_shift.interaction.selected_ingredient_id)
	_progress.value = 0.0
	var lines: PackedStringArray = ["ЛКМ: удерживайте и двигайте."]
	if _shift.interaction.tool_mode == InteractionController.ToolMode.FOLD:
		lines[0] = "Сверните шаурму по четырём краям."
	var hint: String = _message
	for id: StringName in _boards:
		var state: Dictionary = model.draft(id)
		if not state.is_empty():
			var selected: StringName = _shift.interaction.selected_ingredient_id
			if model.can_apply(selected):
				var source: Dictionary = model.source(selected)
				var target: float = source.base_amount * _shift.orders.snapshot(state.order_id).size_multiplier
				_progress.value = 100.0 * state.actual.get(selected, 0.0) / target
				lines.append("№%s · %s %.1f / %.0f ед." % [state.order_id, source.name, state.actual.get(selected, 0.0), target])
			else:
				lines.append("№%s · начинка %.1f ед." % [state.order_id, _solid_amount(state)])
			if state.sauce_coverage.has(selected):
				lines.append("Покрытие соуса: %.0f%%" % (100.0 * state.sauce_coverage[selected]))
			else:
				lines.append("Покрытие начинки: %.0f%%" % (100.0 * state.occupied_cells / (PreparationService.COLUMNS * PreparationService.ROWS)))
			if state.readiness != DishModel.Readiness.ASSEMBLING:
				lines[0] = "Блюдо №%s свёрнуто." % state.order_id
				hint = "Нажмите на свёрнутое блюдо для переноса."
			elif _shift.interaction.tool_mode == InteractionController.ToolMode.FOLD:
				var names: Array[String] = ["левый край", "правый край", "нижний край", "дальний край — скрутить"]
				lines.append("№%s · сгиб %d/4: %s" % [state.order_id, state.fold_step + 1, names[mini(state.fold_step, 3)]])
				hint = "Дождитесь сгиба…" if state.fold_remaining > 0.0 else "ЛКМ: нажмите подсвеченный край лаваша."
		else:
			state = _shift.fulfillment.for_board(id)
			if not state.is_empty():
				lines[0] = "Блюдо №%s: %s" % [state.order_id, "падает" if state.location_id == &"falling" else "на полу" if state.location_id == &"floor" else "в руках" if state.location_id == &"held" else "на гриле" if state.location_id in [&"grill_1", &"grill_2"] else "на выдаче"]
				if state.cooling_started:
					lines.append("После снятия: %.1f с" % state.seconds_since_removed)
				hint = "Готово: откройте «Блюдо» слева."
				if state.readiness == DishModel.Readiness.FOLDED:
					hint = "Дождитесь готовности." if state.location_id == &"grill_1" else "Недоготовлено: верните на гриль."
				if state.readiness == DishModel.Readiness.BURNT:
					hint = "Подгорело: выбросите блюдо."
				if state.location_id in [&"falling", &"floor"]:
					hint = "Кнопка «Пол»: нажмите на блюдо, чтобы подобрать."
				lines.append("Падений: %d" % state.falls)
	for order: Dictionary in _shift.orders.snapshots():
		if not _shift.fulfillment.result(order.id).is_empty():
			lines.append("Заказ №%s выдан · откройте отзыв слева." % order.id)
	var selected: StringName = _shift.interaction.selected_ingredient_id
	var stock: Dictionary = _shift.inventory.stock(selected if model.can_apply(selected) else PreparationService.MEAT_ID)
	lines.append("Запас: %s · расходы: %.2f" % ["∞" if stock.unlimited else "%.1f ед." % stock.remaining, _shift.economy.expenses])
	lines.append("Переработки: %d / 3 · резерв: %.1f ед." % [model.recycling.charges, _shift.inventory.recovered_amount])
	if model.dirt.has_residue:
		lines.append("Остатки можно собрать лопаткой.")
		if model.dirt.held_amount > 0.0:
			lines.append("На лопатке: %.1f ед. → нажмите на мусор." % model.dirt.held_amount)
		if not model.dirt.last_error.is_empty():
			lines.append(model.dirt.last_error)
	lines.append(hint)
	_readout.text = "\n".join(lines)


func _on_world_pressed(target: KitchenFocusArea, _position: Vector3) -> void:
	_stop_painting()
	if not _shift.fulfillment.held_order.is_empty():
		return
	if _can_work() and target.station_id == InventoryService.RECOVERED_INGREDIENT and model.dirt.held_amount > 0.0:
		_message = "Кучка переработана в резерв."
		if not model.recycling.recycle():
			_message = model.recycling.last_error
		model.dirt.last_error = model.recycling.last_error
		refresh()
		return
	if _can_work() and _shift.interaction.tool_mode == InteractionController.ToolMode.SPATULA and target.station_id == &"trash":
		_message = "Остатки выброшены."
		if not model.dirt.dump_to_trash():
			_message = "Лопатка пуста."
		refresh()
		return
	var on_counter: bool = target.station_id == &"work_surface"
	if target.station_id == &"work_surface":
		target = _boards[&"board_1" if _position.x < 0.0 else &"board_2"]
	if not _boards.has(target.station_id):
		return
	if not _can_work():
		_message = "Сначала начните смену."
	elif _shift.interaction.tool_mode == InteractionController.ToolMode.LAVASH:
		if model.place_lavash(target.station_id, _shift.interaction.selected_ingredient_id):
			sync_views()
			_message = "Лист оплачен. Выберите продукт."
		else:
			_message = model.last_error
	elif _shift.interaction.tool_mode == InteractionController.ToolMode.SPATULA:
		_painting_board = target.station_id
		_spatula_source = _surface_uv(target)
		_cleaning_gesture = on_counter or model.draft(target.station_id).is_empty() or not Rect2(Vector2.ZERO, Vector2.ONE).has_point(_spatula_source)
		_message = "Удерживайте лопатку; отпускание останавливает действие."
	elif model.can_apply(_shift.interaction.selected_ingredient_id):
		_painting_board = target.station_id
		_message = "Удерживайте ЛКМ над лавашем."
	else:
		_message = "Выберите лаваш, продукт или соус."
	refresh()


func _advance(delta: float, _elapsed: float) -> void:
	if _can_work() and not _painting_board.is_empty():
		var hit: Dictionary = _shift.interaction.gesture_hit()
		var area := hit.get("collider") as KitchenFocusArea
		var cleaning: bool = _cleaning_gesture
		if area != null and (area.station_id == _painting_board or area.station_id == &"work_surface" or (cleaning and _boards.has(area.station_id))):
			var uv: Vector2 = _surface_uv(_boards[_painting_board])
			if cleaning:
				var placement: Dictionary = _shift.surface.aim_at(area.station_id)
				if not placement.is_empty():
					model.dirt.collect(placement.position, DishModel.GEOMETRY.spatula_units_per_second * delta, placement.surface_id)
			elif area.station_id == _painting_board and Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv) and not model.draft(_painting_board).is_empty():
				_step += 1
				var amount: float = 0.0
				if _shift.interaction.tool_mode == InteractionController.ToolMode.SPATULA:
					var limit: float = DishModel.GEOMETRY.spatula_units_per_second * delta
					if _remove_mode:
						amount = model.remove_filling(_painting_board, uv, limit)
					else:
						amount = model.move_filling(_painting_board, _spatula_source, uv, limit)
				elif model.can_apply(_shift.interaction.selected_ingredient_id):
					amount = model.apply_ingredient(StringName("prep:apply:%d" % _step), _painting_board, _shift.interaction.selected_ingredient_id, uv, delta)
				if amount > 0.0:
					if _shift.interaction.tool_mode == InteractionController.ToolMode.SCOOP:
						sync_views(_painting_board, uv)
					else:
						sync_views()
					_message = "Отпустите ЛКМ, чтобы остановиться."
				elif not model.last_error.is_empty():
					_message = model.last_error
					_stop_painting()
			elif model.can_apply(_shift.interaction.selected_ingredient_id):
				var placement: Dictionary = _shift.surface.aim_at(area.station_id)
				if not placement.is_empty():
					_step += 1
					var amount: float = model.spill(StringName("prep:spill:%d" % _step), _shift.interaction.selected_ingredient_id, placement.position, delta, placement.surface_id)
					_message = "Продукт пролился мимо лаваша." if amount > 0.0 else model.last_error
					_stop_painting()
	refresh()


func _surface_uv(board: KitchenFocusArea) -> Vector2:
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	var plane := Plane(Vector3.UP, board.global_position.y + 0.064)
	var point: Variant = plane.intersects_ray(camera.project_ray_origin(_shift.interaction.pointer_position), camera.project_ray_normal(_shift.interaction.pointer_position))
	if point == null:
		return Vector2(-1, -1)
	var local: Vector3 = board.to_local(point)
	return Vector2(local.x / PreparationService.LAVASH_SIZE.x + 0.5, local.z / PreparationService.LAVASH_SIZE.y + 0.5)


func _can_work() -> bool:
	return not _shift.session.clock.paused and _shift.session.phase in [ShiftSession.Phase.TUTORIAL, ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING] and not (_shift.receipt != null and _shift.receipt.is_open()) and not (_shift.get_node("Overlay/HelpScreen") as Control).visible and not (_shift.fulfillment_panel != null and _shift.fulfillment_panel.is_open()) and not (_shift.menu_panel != null and _shift.menu_panel.is_open())


func sync_views(pouring_board: StringName = &"", pour_from: Vector2 = Vector2.INF) -> void:
	_shift.interaction.carrying_dish = not _shift.fulfillment.held_order.is_empty()
	var alive: Dictionary[StringName, bool] = {}
	var carried: Node3D = _shift.get_node("World/CarriedDish")
	for state: Dictionary in _shift.fulfillment.all_dishes():
		var id: StringName = state.id
		alive[id] = true
		var view: DraftView = _views.get(id)
		if view == null:
			view = DraftView.new()
			view.name = "DraftView"
			carried.add_child(view)
			_views[id] = view
		view.sync(state, pour_from if state.location_id == pouring_board else Vector2.INF)
		var host: Node3D = carried
		if state.location_id in [&"falling", &"floor"]:
			host = _shift.falls.host_for(state, view.filling_top())
		elif state.location_id != &"held":
			for area: Node in _shift.get_node("World/Kitchen/Stations").get_children():
				if area is KitchenFocusArea and area.station_id == state.location_id:
					host = area
					break
		if view.get_parent() != host:
			view.reparent(host, false)
		view.position = Vector3(0, 0.055, 0)
		if state.location_id in [&"grill_1", &"grill_2"]:
			view.position.y = 0.07
		elif state.location_id in [&"delivery_1", &"delivery_2"]:
			view.position.y = -0.075
		elif state.location_id in [&"held", &"falling", &"floor"]:
			view.position = Vector3.ZERO
		view.set_carry_mode(_shift.interaction.tool_mode == InteractionController.ToolMode.CARRY)
	for id: StringName in _views.keys():
		if not alive.has(id):
			_views[id].hide()
			_views[id].queue_free()
			_views.erase(id)
	_shift.falls.prune()
	refresh()


func _stop_painting() -> void:
	_painting_board = &""
	_cleaning_gesture = false
	if _message == "Отпустите ЛКМ, чтобы остановиться.":
		_message = "Нанесение остановлено."
		refresh()


func _solid_amount(state: Dictionary) -> float:
	var total: float = 0.0
	for amount: float in state.cells:
		total += amount
	return total


func show_message(text: String) -> void:
	_message = text
	refresh()
