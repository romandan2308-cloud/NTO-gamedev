extends "res://tests/integration/menu_generation_test.gd"
var _size_label: String = "720"

func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--large" in args:
		_size_label = "1080"
		root.size = Vector2i(1920, 1080)
	var resize_to := Vector2i.ZERO
	if "--wide" in args:
		_size_label = "wide"
		resize_to = Vector2i(1920, 810)
	elif "--classic" in args:
		_size_label = "classic"
		resize_to = Vector2i(1024, 768)
	change_scene_to_file("res://game/ui/main_menu.tscn")
	await settle()
	for node: Node in current_scene.find_children("*","Button",true,false):
		expect(fits(node), "Кнопка меню вне экрана: " + String(node.name))
	await capture("menu")
	await click(current_scene.get_node("Center/Menu/StartButton"))
	await scene_changed
	var shift := current_scene as ShiftController
	shift.set_process(false)
	expect(shift.get_node("Overlay/Margin/Controls/StartShiftButton").visible
		and not shift.get_node("Overlay/Margin/Controls/PauseButton").visible
		and not shift.get_node("Overlay/Margin/Controls/HelpButton").visible
		and not shift.get_node("Overlay/Margin/Controls/BackButton").visible, "При входе раскрыты лишние кнопки")
	shift.set_shortcuts_visible(true)
	if resize_to != Vector2i.ZERO:
		root.mode = Window.MODE_WINDOWED
		root.size = resize_to
		await settle()
		_check_resized_shift(shift, resize_to)
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	shift.orders.create_order(&"1",catalog,&"large",[&"beef",&"cheese_lavash",&"garlic_sauce",&"cucumber",&"pickled_cucumber",&"carrot",&"fries"],&"crispy")
	shift.orders.configure_guest(&"1",0.0,90.0,&"courier")
	shift.receipt.refresh()
	await click(shift.receipt.get_node("ReceiptButton"))
	for id: String in ["Cancel","Close"]:
		expect(fits(shift.receipt.get_node("Modal/CenterContainer/Content/"+id)), "Длинный чек вытеснил действие " + id)
	expect(shift.receipt._text.text.contains("Картофель фри") and shift.receipt._text.text.contains("Поджарка"), "Длинный чек потерял строки")
	expect(shift.interaction._ui_blocked, "Чек пропускает ввод в кухню")
	await capture("receipt")
	await click(shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	expect(shift.receipt._text.text.is_empty() and shift.receipt.get_node("ReceiptButton").tooltip_text.is_empty(), "Состав остаётся после закрытия")
	expect(not shift.receipt.has_node("ReceiptButton/Patience"), "Полоса терпения осталась на кнопке чека")
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	expect(shift.get_node("Overlay/Margin/Controls/PauseButton").visible and not shift.get_node("Overlay/Margin/Controls/StartShiftButton").visible, "После начала смены «Пауза» не заменила кнопку запуска")
	var rig: KitchenCameraRig = shift._camera_rig
	var original_look: Vector2 = rig._overview_drag
	var camera_steps = preload("res://tests/support/kitchen_look_steps.gd")
	var board: Node3D = shift.get_node("World/Kitchen/Stations/Board1")
	camera_steps.aim(rig, board.global_position)
	await settle()
	var badge_layer: Control = shift.get_node("Overlay/StationLabels")
	var board_badge: PanelContainer = badge_layer.get_node("Board1")
	expect(board_badge.is_visible_in_tree() and fits(board_badge) and (board_badge.get_child(0) as Label).text == "Доска 1 · №1",
		"Подпись доски не показывает привязанный заказ целиком")
	var placed: Array[Rect2] = [shift.preparation._hud.get_global_rect(), shift.grill._indicators.get_global_rect()]
	for badge: PanelContainer in badge_layer.get_children():
		if not badge.is_visible_in_tree():
			continue
		var rect: Rect2 = badge.get_global_rect()
		var clear: bool = fits(badge) and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE
		for occupied: Rect2 in placed:
			clear = clear and not rect.intersects(occupied)
		expect(clear, "Подпись %s перекрывает UI или соседнюю подпись" % badge.name)
		placed.append(rect)
	await capture("station-labels")
	camera_steps.drag(rig, (rig._overview_drag - original_look) * KitchenCameraRig.DRAG_PIXELS)
	shift.preparation.model.place_lavash(&"board_1",&"cheese_lavash")
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		shift.fulfillment.fold_edge(&"1",edge)
		shift.session.advance(DishModel.GEOMETRY.fold_seconds)
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"grill_1")
	shift._camera_rig.select_view(&"overview")
	shift.session.advance(5.0)
	var first: ProgressBar = shift.grill._indicator_bars[0]
	var second: ProgressBar = shift.grill._indicator_bars[1]
	expect(shift.grill._indicators.visible and fits(first) and fits(second) and first.value > 0.0 and first.value < 100.0,
		"В общем виде пропал прогресс гриля")
	expect(shift.grill._fills[0].bg_color == GrillController.HEATING_COLOR and second.value == 0.0, "Нагрев и свободный гриль не различаются")
	await capture("overview-heating")
	expect(shift.preparation._hud.visible and fits(shift.preparation._hud), "Панель сборки недоступна в общем виде")

	shift.session.advance(35.0)
	var ready_color: Color = shift.grill._fills[0].bg_color
	expect(first.value == 100.0 and ready_color.r > ready_color.g, "Готовый гриль не стал красным")
	shift.session.advance(0.25)
	expect(shift.grill._fills[0].bg_color != ready_color and shift.grill._indicator_labels[0].text.contains("готово"),
		"Готовый гриль не пульсирует")
	await capture("overview-ready")
	shift.preparation.sync_views()
	shift._camera_rig.select_view(&"grill")
	await process_frame
	await process_frame
	expect(fits(shift.grill._panel),"Подпись готового гриля вытесняет панель за экран")
	await capture("grill")
	await click(shift.get_node("Overlay/Margin/Controls/PauseButton"))
	expect(paused and shift.get_node("Overlay/PauseScreen").visible, "Нет доступной паузы")
	await capture("pause")
	await click(shift.get_node("Overlay/PauseScreen/Center/Buttons/ResumeButton"))
	shift.session.advance(300.0)
	await click(shift.get_node("Overlay/PhoneButton"))
	expect(shift.get_node("Overlay/PhoneSubtitles").visible, "Нет субтитров звонка")
	await capture("phone")
	shift.session.advance(300.0)
	expect(shift.report.visible and fits(shift.report.get_node("MenuButton")) and fits(shift.report.get_node("ReplayButton")), "Действия отчёта обрезаны")
	await capture("report")
	if resize_to != Vector2i.ZERO:
		await click(shift.report.get_node("MenuButton"))
		var background: Control = current_scene.get_node("Background")
		expect(background.size.is_equal_approx(root.get_visible_rect().size), "Фон меню не заполняет изменённое окно")
		await capture("menu-resized")
	if "--capture-interface" in args:
		if resize_to == Vector2i.ZERO:
			await click(shift.report.get_node("MenuButton"))
		await click(current_scene.get_node("Center/Menu/TutorialButton"))
		var tutorial := current_scene as TutorialController
		expect(tutorial.explaining and fits(tutorial._continue), "Кнопка обучения вышла за рамки окна")
		await capture("tutorial")
	if failures == 0: print("PASS: читаемость интерфейса (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)

func fits(control: Control) -> bool:
	return Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(control.get_global_rect())

func _check_resized_shift(shift: ShiftController, requested_size: Vector2i) -> void:
	var visible: Rect2 = root.get_visible_rect()
	var scale: Vector2 = root.get_stretch_transform().get_scale()
	expect(root.size == requested_size, "Окно не приняло запрошенный размер")
	var uniform_scale: float = minf(scale.x, scale.y)
	expect((visible.size * uniform_scale).distance_to(Vector2(requested_size)) < 2.0,
		"Игровая область не заполнила окно с сохранением пропорций")
	var hud: Control = shift.get_node("Overlay/Margin")
	expect(fits(hud) and hud.size.x < 460.0, "Панель смены не помещается в угол окна")
	var rig: KitchenCameraRig = shift._camera_rig
	for name: String in ["Board1", "Board2", "Grill2", "Receipts"]:
		var station: KitchenFocusArea = shift.get_node("World/Kitchen/Stations/" + name)
		preload("res://tests/support/kitchen_look_steps.gd").aim(rig, station.global_position)
		var point: Vector2 = rig.camera.unproject_position(station.global_position)
		expect(visible.has_point(point), "После поворота за кадром рабочая зона " + name)
		if name == "Board1" or name == "Board2":
			expect(shift.interaction._pick(point).get("collider") == station, "Курсор не попадает на видимую доску " + name)

func settle() -> void:
	await process_frame
	await process_frame

func capture(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--capture" not in args and "--capture-kitchen-update" not in args and "--capture-interface" not in args: return
	var folder: String = "user://interface-refresh" if "--capture-interface" in args else (
		"user://kitchen-update" if "--capture-kitchen-update" in args else "res://docs/test_reports/" + ("t38" if "--regression" in args else "t36"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	await RenderingServer.frame_post_draw
	expect(root.get_texture().get_image().save_png(folder.path_join("%s_%s.png" % [label, _size_label])) == OK,"Кадр не сохранён")
