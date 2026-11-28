class_name PreparationController
extends Node

var model: PreparationService
var _shift: ShiftController
var _boards: Dictionary[StringName, KitchenFocusArea] = {}
var _views: Dictionary[StringName, DraftView] = {}
var _painting_board: StringName = &""
var _held_lavash: StringName = &""
var _lavash_preview: MeshInstance3D
var _lavash_material := StandardMaterial3D.new()
var _sauce_press := Vector2.INF
var _sauce_bottles: Dictionary[StringName, SauceBottle] = {}
var _pouring: SauceBottle
var _played_fill_sound: bool = false
var _step: int = 0
var _spatula_source := Vector2(-1, -1)
var _remove_button: CheckButton
var _hud: PanelContainer
var _portion_bars: Dictionary[StringName, ProgressBar] = {}
var _portion_labels: Dictionary[StringName, Label] = {}
var _readout: Label
var _fold_buttons: Dictionary[StringName, Button] = {}
var _unfold_buttons: Dictionary[StringName, Button] = {}
var _message: String = "Зажмите ЛКМ на стопке лаваша и отпустите лист над доской с заказом."


func configure(shift: ShiftController, preparation: PreparationService) -> void:
	_shift = shift
	model = preparation
	for number: int in [1, 2]:
		var id: StringName = StringName("board_%d" % number)
		_boards[id] = shift.get_node("World/Kitchen/Stations/Board%d" % number)
	for name_in_scene: String in ["Sauce0", "Sauce1", "Sauce2"]:
		var station: KitchenFocusArea = shift.get_node("World/Kitchen/Stations/" + name_in_scene)
		var bottle := SauceBottle.new()
		bottle.name = "PourBottle"
		station.add_child(bottle)
		bottle.configure(station, shift.inventory.stock(station.station_id))
		_sauce_bottles[station.station_id] = bottle
	var held_host := Node3D.new()
	held_host.name = "CarriedDish"
	shift.get_node("World").add_child(held_host)
	_lavash_preview = MeshInstance3D.new()
	_lavash_preview.name = "CarriedLavash"
	# Радиус как у листов в стопке, более гладкий край для ближнего плана.
	var sheet := CylinderMesh.new()
	sheet.top_radius = 0.43
	sheet.bottom_radius = 0.43
	sheet.height = 0.018
	sheet.radial_segments = 48
	sheet.rings = 0
	_lavash_preview.mesh = sheet
	_lavash_material.albedo_texture = preload("res://assets/textures/kitchen/flatbread.jpg")
	_lavash_material.roughness = 0.86
	_lavash_preview.material_override = _lavash_material
	_lavash_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lavash_preview.hide()
	shift.get_node("World").add_child(_lavash_preview)
	_hud = PanelContainer.new()
	_hud.name = "PreparationStatus"
	_hud.custom_minimum_size = Vector2(320, 0)
	_hud.add_theme_stylebox_override("panel", shift.get_node("Overlay/Margin").get_theme_stylebox("panel"))
	_readout = Label.new()
	_readout.name = "Readout"
	_readout.custom_minimum_size.x = 286
	_readout.add_theme_font_size_override("font_size", 17)
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tools := VBoxContainer.new()
	tools.name = "Tools"
	tools.add_child(_readout)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GrillController.HEATING_COLOR
	fill.set_corner_radius_all(6)
	for id: StringName in _boards:
		var caption := Label.new()
		caption.add_theme_font_size_override("font_size", 15)
		tools.add_child(caption)
		_portion_labels[id] = caption
		var progress := ProgressBar.new()
		progress.name = "PortionProgress" + String(id).trim_prefix("board_")
		progress.custom_minimum_size.y = 12
		progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		progress.show_percentage = false
		progress.add_theme_stylebox_override("fill", fill)
		tools.add_child(progress)
		_portion_bars[id] = progress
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
	fold.pressed.connect(func() -> void: _shift.folding.begin())
	tools.add_child(fold)
	for board_id: StringName in _boards:
		var next := Button.new()
		next.name = "FoldStep" + String(board_id).trim_prefix("board_")
		next.custom_minimum_size.y = 48
		next.theme_type_variation = &"PrimaryAction"
		next.add_theme_font_size_override("font_size", 18)
		next.pressed.connect(func() -> void: _shift.folding.next_step(board_id))
		next.hide()
		tools.add_child(next)
		_fold_buttons[board_id] = next
		var unfold := Button.new()
		unfold.name = "Unfold" + String(board_id).trim_prefix("board_")
		unfold.custom_minimum_size.y = 40
		unfold.pressed.connect(func() -> void: _shift.folding.unfold(board_id))
		unfold.hide()
		tools.add_child(unfold)
		_unfold_buttons[board_id] = unfold
	_remove_button = CheckButton.new()
	_remove_button.name = "RemoveMode"
	_remove_button.text = "Убрать начинку в отходы"
	_remove_button.toggled.connect(func(_enabled: bool) -> void:
		_shift.interaction.select_tool(InteractionController.ToolMode.SPATULA))
	tools.add_child(_remove_button)
	_hud.add_child(tools)
	shift.get_node("Overlay").add_child(_hud)
	_hud.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hud.offset_left = -344.0
	_hud.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.offset_right = -24.0
	_hud.offset_top = 130.0
	shift.interaction.world_pressed.connect(_on_world_pressed)
	shift.interaction.world_released.connect(func(_target: KitchenFocusArea, _position: Vector3) -> void: _stop_painting())
	shift.interaction.world_drop_target.connect(_drop_lavash)
	shift.interaction.gesture_cancelled.connect(_stop_painting)
	shift.interaction.gesture_cancelled.connect(_cancel_lavash)
	shift.interaction.selection_changed.connect(sync_views)
	shift._camera_rig.view_changed.connect(func(_view: StringName) -> void: refresh())
	shift.session.simulation_advanced.connect(_advance)
	refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_S and event.physical_keycode != KEY_S:
		return
	if _hud == null or not _hud.is_visible_in_tree() or not _held_lavash.is_empty():
		return
	_remove_button.set_pressed_no_signal(false)
	_shift.interaction.select_tool(InteractionController.ToolMode.SPATULA)
	show_message("Зажмите ЛКМ над начинкой и переместите её по лавашу.")
	get_viewport().set_input_as_handled()


func refresh() -> void:
	if _hud == null:
		return
	for id: StringName in _sauce_bottles:
		_sauce_bottles[id].update_amount(float(_shift.inventory.stock(id).remaining))
	_hud.visible = _shift._camera_rig.current_view == KitchenCameraRig.OVERVIEW and _can_work() and _shift.fulfillment.held_order.is_empty()
	var selected: StringName = _shift.interaction.selected_ingredient_id
	var source: Dictionary = model.source(selected) if model.can_apply(selected) else {}
	var lines: PackedStringArray = ["ЛКМ: удерживайте и двигайте."]
	var folding_active: bool = false
	var hint: String = _message
	for id: StringName in _boards:
		var state: Dictionary = model.draft(id)
		var next: Button = _fold_buttons[id]
		next.visible = _shift.folding != null and _shift.folding.can_fold(id, state)
		if next.visible:
			folding_active = true
			next.disabled = state.fold_remaining > 0.0
			var step_label: String = "Сгиб выполняется…" if next.disabled else FoldingController.STEP_LABELS[state.fold_step]
			next.text = "Доска %s · %s" % [String(id).trim_prefix("board_"), step_label]
		var unfold: Button = _unfold_buttons[id]
		unfold.visible = not state.is_empty() and state.can_unfold and _shift.orders.snapshot(state.order_id).state == "active"
		if unfold.visible:
			var action: String = "Развернуть" if state.fold_step > 0 or state.fold_remaining > 0.0 else "Расправить лаваш"
			unfold.text = "Доска %s · %s" % [String(id).trim_prefix("board_"), action]
		var show_portion: bool = not source.is_empty() and not state.is_empty() and state.readiness == DishModel.Readiness.ASSEMBLING
		_portion_bars[id].visible = show_portion
		_portion_labels[id].visible = show_portion
		if show_portion:
			var order: Dictionary = _shift.orders.snapshot(state.order_id)
			var target: float = source.base_amount * order.size_multiplier
			_portion_bars[id].value = 100.0 * state.actual.get(selected, 0.0) / target
			_portion_labels[id].text = "Доска %s · %s" % [String(id).trim_prefix("board_"), source.name]
		if not state.is_empty():
			if state.readiness != DishModel.Readiness.ASSEMBLING:
				lines[0] = "Блюдо №%s свёрнуто." % state.order_id
				hint = "Нажмите на свёрнутое блюдо для переноса."
			elif next.visible:
				lines.append("№%s · сгиб %d/4" % [state.order_id, state.fold_step + 1])
		else:
			state = _shift.fulfillment.for_board(id)
			if not state.is_empty():
				lines[0] = "Блюдо №%s: %s" % [state.order_id, "падает" if state.location_id == &"falling" else "на полу" if state.location_id == &"floor" else "в руках" if state.location_id == &"held" else "на гриле" if state.location_id in [&"grill_1", &"grill_2"] else "на выдаче"]
				hint = "Готово: перенесите блюдо на свободный поднос."
				if state.readiness == DishModel.Readiness.FOLDED:
					hint = "Дождитесь готовности." if state.location_id in [&"grill_1", &"grill_2"] else "Недоготовлено: верните на гриль."
				if state.readiness == DishModel.Readiness.BURNT:
					hint = "Подгорело: выбросите блюдо."
				if state.location_id in [&"falling", &"floor"]:
					hint = "В общем виде нажмите на упавшее блюдо, чтобы подобрать."
	if folding_active:
		lines[0] = "Сворачивание шаурмы"
		hint = _shift.folding.hint
	if not hint.is_empty():
		lines.append(hint)
	if not source.is_empty() and not _shift.inventory.has_stock(selected):
		lines.append("Продукт закончился.")
	if not _held_lavash.is_empty():
		lines = ["Лаваш в руках", "Отпустите ЛКМ над доской с заказом."]
	_readout.text = "\n".join(lines)


func _on_world_pressed(target: KitchenFocusArea, _position: Vector3) -> void:
	_stop_painting()
	if not _shift.fulfillment.held_order.is_empty():
		return
	if _shift.interaction.tool_mode == InteractionController.ToolMode.LAVASH and target.station_id == _shift.interaction.selected_ingredient_id:
		_begin_lavash_drag(target.station_id)
		return
	if target.station_id == &"work_surface":
		if _shift.interaction.tool_mode == InteractionController.ToolMode.SPATULA:
			return
		target = _boards[&"board_1" if _position.x < 0.0 else &"board_2"]
	if not _boards.has(target.station_id):
		return
	if not _can_work():
		_message = "Сначала начните смену."
	elif _shift.interaction.tool_mode == InteractionController.ToolMode.LAVASH:
		_message = "Зажмите ЛКМ на стопке и перетащите лист на доску."
	elif _shift.interaction.tool_mode == InteractionController.ToolMode.SPATULA:
		_spatula_source = _surface_uv(target)
		if not model.draft(target.station_id).is_empty() and Rect2(Vector2.ZERO, Vector2.ONE).has_point(_spatula_source):
			_painting_board = target.station_id
			_message = "Удерживайте лопатку над начинкой на лаваше."
	elif model.can_apply(_shift.interaction.selected_ingredient_id):
		_painting_board = target.station_id
		if _shift.interaction.tool_mode == InteractionController.ToolMode.SAUCE:
			var uv: Vector2 = _surface_uv(target)
			if Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv):
				_sauce_press = uv
		_message = "Удерживайте ЛКМ над лавашем."
	else:
		_message = "Выберите лаваш, продукт или соус."
	refresh()


## Показывает лист под курсором. Запас меняется только после укладки.
func _begin_lavash_drag(ingredient: StringName) -> void:
	if not _can_work():
		show_message("Сначала начните смену.")
		return
	if not _shift.inventory.has_stock(ingredient):
		show_message("Этот лаваш закончился.")
		return
	_held_lavash = ingredient
	_shift.interaction.dragging_lavash = true
	_lavash_material.albedo_color = Color(0.83, 0.69, 0.47) if ingredient == &"plain_lavash" else Color(0.98, 0.65, 0.23)
	_update_lavash_preview()
	_lavash_preview.show()
	refresh()


func _process(_delta: float) -> void:
	if not _held_lavash.is_empty():
		_update_lavash_preview()


func _update_lavash_preview() -> void:
	var camera: Camera3D = _shift._camera_rig.camera
	var cursor: Vector2 = _shift.interaction.pointer_position
	var point: Vector3 = camera.project_position(cursor, 1.35)
	var angle: Basis = camera.global_basis * Basis(Vector3.RIGHT, deg_to_rad(36.0)) * Basis(Vector3.UP, deg_to_rad(-8.0))
	_lavash_preview.global_transform = Transform3D(angle.scaled(Vector3.ONE * 0.68), point)


## Отпускание вне доски возвращает лист в стопку без расхода.
func _drop_lavash(target: KitchenFocusArea) -> void:
	if _held_lavash.is_empty():
		return
	var ingredient: StringName = _held_lavash
	_clear_lavash_drag()
	if target == null or not _boards.has(target.station_id) or not _can_work():
		show_message("Лист возвращён. Отпустите его над доской с заказом.")
	elif model.place_lavash(target.station_id, ingredient):
		sync_views()
		_snap_filling()
		show_message("Лаваш на доске. Выберите начинку.")
	else:
		show_message(model.last_error)


func _cancel_lavash() -> void:
	if not _held_lavash.is_empty():
		_clear_lavash_drag()
		show_message("Лист возвращён в стопку.")


func _clear_lavash_drag() -> void:
	_held_lavash = &""
	_shift.interaction.dragging_lavash = false
	_lavash_preview.hide()


func _advance(delta: float, _elapsed: float) -> void:
	var pouring: bool = false
	if _can_work() and not _painting_board.is_empty():
		var hit: Dictionary = _shift.interaction.gesture_hit()
		var area := hit.get("collider") as KitchenFocusArea
		if area != null and area.station_id in [_painting_board, &"work_surface"]:
			var uv: Vector2 = _surface_uv(_boards[_painting_board])
			var start_stroke: bool = _sauce_press.is_finite()
			if start_stroke:
				uv = _sauce_press
			if area.station_id == _painting_board and Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv) and not model.draft(_painting_board).is_empty():
				_step += 1
				var amount: float = 0.0
				if _shift.interaction.tool_mode == InteractionController.ToolMode.SPATULA:
					var limit: float = DishModel.GEOMETRY.spatula_units_per_second * delta
					if _remove_button.button_pressed:
						amount = model.remove_filling(_painting_board, uv, limit)
					else:
						amount = model.move_filling(_painting_board, _spatula_source, uv, limit)
				elif model.can_apply(_shift.interaction.selected_ingredient_id):
					amount = model.apply_ingredient(StringName("prep:apply:%d" % _step), _painting_board,
						_shift.interaction.selected_ingredient_id, uv, delta, start_stroke)
				if amount > 0.0:
					_sauce_press = Vector2.INF
					var ingredient: StringName = _shift.interaction.selected_ingredient_id
					if _shift.interaction.tool_mode in [InteractionController.ToolMode.SCOOP, InteractionController.ToolMode.SAUCE]:
						sync_views(_painting_board, uv)
						_snap_filling()
					else:
						sync_views()
					if _shift.interaction.tool_mode == InteractionController.ToolMode.SAUCE and _sauce_bottles.has(ingredient):
						var id: StringName = model.draft(_painting_board).id
						_dispense(ingredient, _views[id].sauce_landing(uv))
						pouring = true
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
					var ingredient: StringName = _shift.interaction.selected_ingredient_id
					if amount > 0.0 and _sauce_bottles.has(ingredient):
						_dispense(ingredient, placement.position)
						pouring = true
					else:
						_stop_painting()
	if not pouring and _pouring != null:
		_end_pour()
	refresh()


func _snap_filling() -> void:
	if not _played_fill_sound and _shift.audio != null:
		_shift.audio.players[&"filling"].play()
		_played_fill_sound = true


func _dispense(ingredient: StringName, landing: Vector3) -> void:
	var bottle: SauceBottle = _sauce_bottles[ingredient]
	if _pouring != bottle:
		_end_pour()
		_pouring = bottle
	bottle.dispense(landing)


func _end_pour() -> void:
	if _pouring != null:
		_pouring.reset()
		_pouring = null


func _surface_uv(board: KitchenFocusArea) -> Vector2:
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	var plane := Plane(Vector3.UP, board.global_position.y + 0.064)
	var point: Variant = plane.intersects_ray(camera.project_ray_origin(_shift.interaction.pointer_position), camera.project_ray_normal(_shift.interaction.pointer_position))
	if point == null:
		return Vector2(-1, -1)
	var local: Vector3 = board.to_local(point)
	return Vector2(local.x / PreparationService.LAVASH_SIZE.x + 0.5, local.z / PreparationService.LAVASH_SIZE.y + 0.5)


func _can_work() -> bool:
	return not _shift.session.clock.paused and _shift.session.phase in [ShiftSession.Phase.SHIFT, ShiftSession.Phase.CLOSING] and not (_shift.receipt != null and _shift.receipt.is_open()) and not (_shift.get_node("Overlay/HelpScreen") as Control).visible and not (_shift.fulfillment_panel != null and _shift.fulfillment_panel.is_open())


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
	_played_fill_sound = false
	_end_pour()
	_painting_board = &""
	_sauce_press = Vector2.INF
	if _message == "Отпустите ЛКМ, чтобы остановиться.":
		_message = "Нанесение остановлено."
		refresh()


func show_message(text: String) -> void:
	_message = text
	refresh()
