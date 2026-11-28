extends SceneTree

var _checks: int = 0
var _failures: int = 0
var _presses: int = 0
var _releases: int = 0
var _held: bool = false
var _pickups: int = 0
var _drops: int = 0
var _shift: ShiftController
var _rig: KitchenCameraRig
var _router: InteractionController
var _probe: KitchenFocusArea


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(20.0).timeout.connect(func() -> void:
		push_error("Проверка приоритета UI не завершилась за 20 секунд")
		await AudioTestCleanup.finish(self,1))
	if change_scene_to_file("res://game/shift/shift.tscn") != OK:
		await AudioTestCleanup.finish(self,1)
		return
	await _settle()
	_shift = current_scene as ShiftController
	_shift.set_process(false)
	_shift.set_shortcuts_visible(true)
	await process_frame
	await process_frame
	_rig = _shift.get_node("World/Kitchen/CameraRig")
	_router = _shift.interaction
	_router.world_pressed.connect(_on_world_pressed)
	_router.world_released.connect(_on_world_released)
	_expect(not root.physics_object_picking, "Остался второй обработчик object picking")
	await _check_product_selection()
	_expect(not _shift.has_node("Overlay/Margin/Controls/InspectButton"), "Кнопка осмотра осталась на панели")
	_rig.select_view(&"grill")
	await _settle()
	await _click_button("Overlay/Navigation/ReturnToOverview")
	_expect(_rig.current_view == &"overview" and _router.selected_ingredient_id.is_empty()
		and _router.selected_station_id.is_empty(), "Общий вид не сбросил выбор")

	# Измеряем реальную кнопку окна, затем ставим объект точно под неё.
	await _click_button("Overlay/Margin/Controls/HelpButton")
	var help: Control = _shift.get_node("Overlay/HelpScreen")
	var close_button: Button = _shift.get_node("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	var point: Vector2 = close_button.get_global_rect().get_center()
	_expect(help.visible and root.get_visible_rect().has_point(point), "Помощь или её кнопка недоступны")
	await _click_button("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	_rig.select_view(&"overview")
	_create_probe()
	await _place_probe(point)

	# Контроль: без окна те же координаты действительно попадают в объект.
	var before: Vector2i = _counts()
	await _click_at(point)
	_expect(_counts() == before + Vector2i(1, 1), "Контрольный клик не даёт ровно одну пару событий мира")
	_expect(_held and _pickups == 1 and _drops == 0 and _router.selected_station_id == &"test_probe", "Тестовый объект не захвачен")
	await _click_button("Overlay/Margin/Controls/HelpButton")
	before = _counts()
	await _click_at(point) # Закрыть поверх захваченного объекта.
	_expect(not help.visible, "Закрыть не скрывает помощь")
	_expect(_counts() == before and _held and _drops == 0, "Закрытие окна вызвало действие или отпускание предмета")
	_expect(not _router.gesture_active, "После закрытия остался незавершённый жест")
	await _click_at(point)
	_expect(_counts() == before + Vector2i(1, 1) and not _held and _drops == 1, "Следующий намеренный клик не отпускает ровно один раз")

	# Неподвижный фон панели тоже должен перекрывать рабочую зону.
	point = Vector2(600, 450)
	await _place_probe(point)
	await _click_button("Overlay/Margin/Controls/HelpButton")
	before = _counts()
	await _click_at(point)
	_expect(_counts() == before and help.visible, "Клик по фону панели прошёл в мир")
	await _click_button("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	await _click_at(point)
	_expect(_counts() == before + Vector2i(1, 1), "Без панели контрольная зона не кликается")

	# Тело немодальной верхней панели и обычная кнопка также блокируют мир.
	for ui_point: Vector2 in [Vector2(30, 24), (_shift.get_node("Overlay/Margin/Controls/HelpButton") as Button).get_global_rect().get_center()]:
		await _place_probe(ui_point)
		before = _counts()
		await _click_at(ui_point)
		_expect(_counts() == before, "Верхняя панель или её кнопка пропустила клик")
	if help.visible:
		await _click_button("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	point = Vector2(600, 450)
	await _place_probe(point)

	# Down в UI и up в мире не образуют мировой жест.
	before = _counts()
	_send_button(Vector2(30, 24), true)
	_send_button(point, false)
	await _settle()
	_expect(_counts() == before and not _router.gesture_active, "Жест из UI завершился действием мира")
	# Down в мире и up в UI отменяют жест без ложного release.
	_send_button(point, true)
	_expect(_router.gesture_active, "Мировое нажатие не начало жест")
	_send_button(Vector2(30, 24), false)
	await _settle()
	_expect(_counts() == before + Vector2i(1, 0) and not _router.gesture_active, "Отпускание над UI не отменило мировой жест")
	# Быстрая новая пара событий не должна отменяться deferred-cleanup старой.
	before = _counts()
	_send_button(point, true)
	_send_button(point, false)
	_send_button(point, true)
	await _settle()
	_expect(_counts() == before + Vector2i(2, 1) and _router.gesture_active, "Очистка предыдущего release отменила новое нажатие")
	_send_button(point, false)
	await _settle()

	before = _counts()
	_send_button(point, true)
	# Открытие окна во время удержания не должно генерировать отпускание.
	help.show()
	_send_button(point, false)
	await _settle()
	_expect(_counts() == before + Vector2i(1, 0) and not _router.gesture_active, "Открытие панели превратило отмену в отпускание")
	await _click_button("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	_send_button(point, true)
	before = _counts()
	_router.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_send_button(point, false)
	await _settle()
	_expect(_counts() == before and not _router.gesture_active, "Потеря фокуса оставила захват или ложный release")

	await _click_button("Overlay/Margin/Controls/StartShiftButton")
	await _click_button("Overlay/Margin/Controls/HelpButton")
	var elapsed: float = _shift.session.shift_elapsed_seconds
	_shift.session.advance(1.0)
	_expect(not paused and _shift.session.shift_elapsed_seconds == elapsed + 1.0, "Обычное окно остановило время")
	await _click_button("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	_send_button(point, true)
	before = _counts()
	_shift.session.pause()
	_expect(not _router.gesture_active, "Пауза сохранила мировой жест")
	_send_button(point, false)
	await _click_at(point)
	_expect(_counts() == before, "На паузе сработало действие мира")
	await _click_button("Overlay/PauseScreen/Center/Buttons/ResumeButton")
	await _click_at(point)
	_expect(_counts() == before + Vector2i(1, 1), "После паузы маршрутизация не восстановилась")
	_shift.session.advance(600.0)
	before = _counts()
	await _click_at(point)
	_expect(_shift.session.phase == ShiftSession.Phase.REPORT and _counts() == before, "В REPORT доступны действия мира")
	# Выход очищает флаги viewport и паузу; повторный вход не наследует выбор.
	await _click_button("Overlay/ReportPanel/Frame/Layout/Footer/MenuButton")
	_expect(not paused, "Выход оставил дерево на паузе")
	_expect(root.physics_object_picking, "Выход не восстановил picking viewport")
	if change_scene_to_file("res://game/shift/shift.tscn") != OK:
		await AudioTestCleanup.finish(self,1)
		return
	await _settle()
	var fresh := current_scene as ShiftController
	_expect(fresh.interaction.selected_ingredient_id.is_empty() and not fresh.interaction.gesture_active, "Новая смена унаследовала инструмент или жест")
	if _failures == 0:
		print("PASS: маршрутизация мыши и приоритет UI (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _check_product_selection() -> void:
	var areas: Dictionary[StringName, KitchenFocusArea] = {}
	for node: Node in _shift.get_node("World/Kitchen").find_children("*", "Area3D", true, false):
		var area := node as KitchenFocusArea
		areas[area.station_id] = area
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	for ingredient: IngredientDefinition in loaded.catalog.ingredients:
		var area: KitchenFocusArea = areas[ingredient.id]
		_rig.select_view(area.view_id)
		await _settle()
		# Нижняя полка частично закрыта верхней: кликаем по видимому переднему краю.
		var target: Vector3 = area.global_position + Vector3(0, 0, 0.45) if ingredient.id == &"cheese_lavash" else area.global_position
		var point: Vector2 = _rig.camera.unproject_position(target)
		var before: int = _presses
		await _click_at(point)
		_expect(_presses == before + 1 and _router.selected_ingredient_id == ingredient.id, "Контейнер не выбирает продукт ровно один раз: %s" % ingredient.id)
		var expected: InteractionController.ToolMode = InteractionController.ToolMode.SCOOP
		if ingredient.category == "sauce":
			expected = InteractionController.ToolMode.SAUCE
		elif ingredient.category == "lavash":
			expected = InteractionController.ToolMode.LAVASH
		_expect(_router.tool_mode == expected and _router.selected_ingredient() == ingredient, "Контейнер не выбрал соответствующий инструмент: %s" % ingredient.id)
		_expect((_shift.get_node("Overlay/Navigation/ViewName") as Label).text.contains(ingredient.display_name), "Выбор продукта не отражён в UI")
	var selected: StringName = _router.selected_ingredient_id
	_rig.select_view(&"overview")
	await _click_at(_rig.camera.unproject_position(areas[&"board_1"].global_position))
	_expect(_router.selected_station_id == &"board_1" and _router.selected_ingredient_id == selected, "Выбор доски потерял выбранный продукт")
	var mode: InteractionController.ToolMode = _router.tool_mode
	var view: StringName = _rig.current_view
	await _click_button("Overlay/Margin/Controls/HelpButton")
	await _click_button("Overlay/HelpScreen/Center/Panel/Buttons/CloseButton")
	_expect(_router.selected_ingredient_id == selected and _router.tool_mode == mode and _router.selected_station_id == &"board_1" and _rig.current_view == view, "Окно помощи изменило выбранные продукт, инструмент, доску или ракурс")


func _create_probe() -> void:
	_probe = KitchenFocusArea.new()
	_probe.station_id = &"test_probe"
	_probe.view_id = &"overview"
	_probe.collision_layer = 2
	_probe.collision_mask = 0
	_probe.monitoring = false
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.4, 0.2)
	collision.shape = shape
	_probe.add_child(collision)
	_shift.get_node("World").add_child(_probe)


func _place_probe(point: Vector2) -> void:
	_probe.global_transform = Transform3D(_rig.camera.global_basis, _rig.camera.project_ray_origin(point) + _rig.camera.project_ray_normal(point) * 2.8)
	await _settle()


func _on_world_pressed(target: KitchenFocusArea, _position: Vector3) -> void:
	_presses += 1
	# Только модельный захват в тесте, без приготовления/физики в игре.
	if target == _probe:
		_held = not _held
		if _held:
			_pickups += 1
		else:
			_drops += 1


func _on_world_released(_target: KitchenFocusArea, _position: Vector3) -> void:
	_releases += 1


func _counts() -> Vector2i:
	return Vector2i(_presses, _releases)


func _click_button(path: String) -> void:
	var button := _shift.get_node(path) as Button
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "Недоступна кнопка %s" % path)
	await _click_at(button.get_global_rect().get_center())


func _click_at(point: Vector2) -> void:
	_send_button(point, true)
	_send_button(point, false)
	await _settle()


func _send_button(point: Vector2, pressed: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	root.push_input(event, true)


func _settle() -> void:
	await process_frame
	await physics_frame
	await process_frame


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
