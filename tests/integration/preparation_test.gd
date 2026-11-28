extends SceneTree

const Carrying = preload("res://tests/support/carry_steps.gd")
const Folding = preload("res://tests/support/folding_steps.gd")
const LavashDrag = preload("res://tests/support/lavash_drag_steps.gd")
const CameraLookSteps = preload("res://tests/support/kitchen_look_steps.gd")

const IDS: Array[StringName] = [&"chicken", &"plain_lavash", &"cucumber", &"carrot", &"basic_sauce"]

class Fixture extends RefCounted:
	var orders := OrderService.new()
	var economy := EconomyService.new()
	var inventory: InventoryService
	var model: PreparationService


	func _init(catalog: GameDataCatalog) -> void:
		inventory = InventoryService.create(catalog, economy).inventory
		orders.create_order(&"1", catalog, &"medium", IDS)
		orders.create_order(&"2", catalog, &"large", IDS)
		model = PreparationService.new(orders, inventory, catalog)


var _checks: int = 0
var _failures: int = 0
var _catalog: GameDataCatalog
var _shift: ShiftController
var _held: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(20.0).timeout.connect(func() -> void:
		push_error("Проверка нанесения не завершилась за 20 секунд")
		await AudioTestCleanup.finish(self,1))
	if ("--capture" in OS.get_cmdline_user_args() or "--capture-lavash" in OS.get_cmdline_user_args()) and DisplayServer.get_name() == "headless":
		push_error("Для снимков нужен реальный рендерер")
		await AudioTestCleanup.finish(self,1)
		return
	_catalog = GameDataCatalog.load_checked().catalog
	_test_lavash_and_guards()
	_test_time_and_distribution()
	_test_depletion_and_snapshots()
	await _test_ui()
	if _failures == 0:
		print("PASS: лаваш и ручное нанесение мяса (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_lavash_and_guards() -> void:
	var f := Fixture.new(_catalog)
	var empty := PreparationService.new(OrderService.new(), f.inventory, _catalog)
	_expect(not empty.place_lavash(&"board_1", &"plain_lavash") and f.economy.expenses == 0.0, "Лист оплачен на доске без заказа")
	_expect(f.orders.board_order(&"board_1") == &"1" and f.orders.board_order(&"board_2") == &"2", "Заказы не назначились автоматически")
	_expect(f.model.apply_meat(&"no-sheet", &"board_1", Vector2(0.5, 0.5), 3.0) == 0.0 and f.economy.entries().is_empty(), "Мясо нанесено до лаваша")
	_expect(not f.model.place_lavash(&"board_1", &"chicken"), "Курица принята за лист")
	_expect(f.model.place_lavash(&"board_1", &"plain_lavash") and f.economy.expenses == 8.0, "Лист не оплачен ровно один раз")
	_expect(not f.model.place_lavash(&"board_1", &"plain_lavash") and not f.model.place_lavash(&"board_1", &"cheese_lavash") and f.economy.expenses == 8.0, "Повторное нажатие заменило/повторно оплатило лист")
	_expect(f.model.place_lavash(&"board_2", &"cheese_lavash") and f.inventory.stock(&"cheese_lavash").remaining == 7.0 and f.economy.expenses == 22.0, "Сырный лист не уменьшил конечный запас")
	_expect(f.model.draft(&"board_1").target_amount == 100.0 and f.model.draft(&"board_2").target_amount == 125.0, "Норма мяса не учитывает размер заказа")
	for point: Vector2 in [Vector2(-0.01, 0.5), Vector2(0.5, 1.01), Vector2(NAN, 0.5)]:
		_expect(f.model.apply_meat(&"bad", &"board_1", point, 1.0) == 0.0, "Расход за пределами лаваша")
	for seconds: float in [0.0, -1.0, NAN, INF]:
		_expect(f.model.apply_meat(&"bad", &"board_1", Vector2(0.5, 0.5), seconds) == 0.0, "Недопустимое время нанесения принято")
	_expect(f.economy.expenses == 22.0 and f.inventory.stock(&"chicken").remaining == 700.0, "Ошибочное нанесение изменило деньги или запас")
	f.orders.cancel(&"1")
	_expect(f.model.apply_meat(&"cancelled", &"board_1", Vector2(0.5, 0.5), 3.0) == 0.0 and not f.model.draft(&"board_1").is_empty() and f.economy.expenses == 22.0, "Отмена позволила нанесение или уничтожила оплаченный лист")


func _test_time_and_distribution() -> void:
	var still := _ready_fixture()
	var moving := _ready_fixture()
	_near(still.model.apply_meat(&"still", &"board_1", Vector2(0.5, 0.5), 3.0), 100.0 * 2.0 / 3.0, "Начинка расходуется с прежней скоростью")
	still.model.apply_meat(&"rest", &"board_1", Vector2(0.5, 0.5), 1.5)
	_near(still.model.draft(&"board_1").meat_amount, 100.0, "Средняя порция не набралась за 4,5 секунды")
	for step: int in range(30):
		moving.model.apply_meat(StringName("move:%d" % step), &"board_1", Vector2((step + 0.5) / 30.0, 0.4), 0.15)
	_near(moving.model.draft(&"board_1").meat_amount, 100.0, "Движение или частота кадров изменили количество")
	_near(still.economy.expenses, 43.0, "Неверная стоимость листа и нормы мяса")
	_near(moving.economy.expenses, still.economy.expenses, "Траектория изменила стоимость того же количества")
	_expect(still.model.draft(&"board_1").occupied_cells == 1 and moving.model.draft(&"board_1").occupied_cells == 9, "Распределение не различает точку и движение")
	var sum: float = 0.0
	for amount: float in moving.model.draft(&"board_1").cells:
		sum += amount
	_near(sum, 100.0, "Объём в ячейках не совпадает с расходом")
	_expect(still.model.apply_meat(&"still", &"board_1", Vector2(0.5, 0.5), 3.0) == 0.0, "Повтор ID списал продукт")
	_near(still.model.draft(&"board_1").meat_amount, 100.0, "Повтор ID создал вторую визуальную порцию")
	var half := _ready_fixture()
	half.model.apply_meat(&"half", &"board_1", Vector2.ZERO, 2.25)
	_near(half.model.draft(&"board_1").meat_amount, 50.0, "Объём не пропорционален времени")
	half.model.apply_meat(&"corner", &"board_1", Vector2.ONE, 2.25)
	_expect(half.model.draft(&"board_1").occupied_cells == 2, "Граница лаваша не попала в конечную ячейку")


func _test_depletion_and_snapshots() -> void:
	var f := _ready_fixture()
	f.inventory.consume(&"previous-use", &"chicken", 699.75)
	_near(f.model.apply_meat(&"last", &"board_1", Vector2(0.5, 0.5), 1.0), 0.25, "Последняя порция превысила остаток")
	var entries: int = f.economy.entries().size()
	_expect(f.inventory.stock(&"chicken").remaining == 0.0 and f.model.apply_meat(&"empty", &"board_1", Vector2(0.5, 0.5), 1.0) == 0.0 and f.economy.entries().size() == entries, "При нулевом запасе нанесение продолжается")
	_near(f.economy.expenses, 253.0, "Последняя дробная порция неверно оплачена")
	var copy: Dictionary = f.model.draft(&"board_1")
	copy.meat_amount = 999.0
	copy.cells[0] = 999.0
	_expect(f.model.draft(&"board_1").meat_amount == 0.25 and f.model.draft(&"board_1").cells[0] == 0.0, "Изменение снимка изменило заготовку")
	var source := ResourceLoader.load(GameDataCatalog.DEFAULT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GameDataCatalog
	var isolated := Fixture.new(source)
	source.find_size(&"medium").multiplier.value = 2.0
	source.find_ingredient(&"chicken").base_amount.value = 999.0
	source.balance.ingredient_application_seconds.value = 999.0
	isolated.model.place_lavash(&"board_1", &"plain_lavash")
	isolated.model.apply_meat(&"snapshot", &"board_1", Vector2(0.5, 0.5), 4.5)
	_expect(isolated.model.draft(&"board_1").target_amount == 100.0 and isolated.model.draft(&"board_1").meat_amount == 100.0, "Мутация каталога изменила принятую норму или скорость")


func _test_ui() -> void:
	await _open_working_scene()
	var rig: KitchenCameraRig = _shift._camera_rig
	var chicken_tray: MultiMeshInstance3D = _shift.get_node("World/Kitchen/Stations/Ingredient_chicken/StyledFood")
	var tray: MultiMesh = chicken_tray.multimesh
	_expect(tray.visible_instance_count == tray.instance_count and tray.instance_count > 40, "Контейнер курицы выглядит пустым в начале смены")
	var board: Node3D = _shift.get_node("World/Kitchen/Stations/Board1")
	var camera_start: Transform3D = rig.camera.global_transform
	CameraLookSteps.aim(rig, board.global_position)
	_expect(rig.current_view == &"overview" and rig.camera.global_position == camera_start.origin
		and not rig.camera.global_basis.is_equal_approx(camera_start.basis), "Во время сборки камера не повернулась на месте")
	_expect(_shift.interaction.selected_ingredient_id == &"chicken", "Поворот камеры сбросил выбранную начинку")
	var aimed: Transform3D = rig.camera.global_transform
	var point: Vector2 = _board_point(Vector2(0.5, 0.5))
	_send_button(point, true)
	_shift.session.advance(4.5)
	_expect(_shift.audio.players[&"filling"].playing, "Добавление начинки осталось без щелчка")
	_send_button(point, false)
	_expect(rig.camera.global_transform.is_equal_approx(aimed) and rig.current_view == &"overview", "Клик по доске изменил ракурс")
	_near(_mass(), 100.0, "Удержание мыши в сцене не добавило мясо")
	_expect(tray.visible_instance_count < tray.instance_count and tray.visible_instance_count > 0, "Нанесение не уменьшило видимое количество курицы")
	var bar: ProgressBar = _shift.preparation._portion_bars[&"board_1"]
	_expect(bar.visible and not bar.show_percentage and is_equal_approx(bar.value, bar.max_value)
		and not _shift.preparation._portion_bars[&"board_2"].visible, "Шкала порции скрыта, содержит проценты или показана для пустой доски")
	_expect(_shift.preparation.model.draft(&"board_1").occupied_cells == 1, "Неподвижная мышь распределила мясо по другим ячейкам")
	await _capture("stationary")
	# Последний остаток в реальной сцене: даже длительное удержание не создаёт лишнего мяса.
	_shift.inventory.consume(&"test:used-elsewhere", &"chicken", 599.75)
	_expect(tray.visible_instance_count == 1, "Последний остаток пропал из контейнера до расхода")
	_send_button(point, true)
	_shift.session.advance(1.0)
	_near(_mass(), 100.25, "В сцене выдано больше последнего остатка")
	var entries: int = _shift.economy.entries().size()
	_shift.session.advance(1.0)
	_send_button(point, false)
	_expect(_shift.inventory.stock(&"chicken").remaining == 0.0 and _shift.economy.entries().size() == entries, "Пустой контейнер продолжил расход в сцене")
	_expect(tray.visible_instance_count == 0, "Исчерпанный контейнер показывает продукты")
	_near(_shift.economy.expenses, 253.0, "Конечный расход сцены неверен")
	_expect((_shift.get_node("Overlay/PreparationStatus/Tools/Readout") as Label).text.contains("Продукт закончился."), "HUD не показывает исчерпание")
	await _capture("depleted")
	# Повторный вход и такой же объём с движением — сравнение с чистого листа.
	await _open_working_scene()
	var fresh: MultiMeshInstance3D = _shift.get_node("World/Kitchen/Stations/Ingredient_chicken/StyledFood")
	_expect(fresh.multimesh.visible_instance_count == fresh.multimesh.instance_count, "Новая смена сохранила пустой контейнер")
	_send_button(_board_point(Vector2(0.1, 0.35)), true)
	for step: int in range(9):
		_motion(_board_point(Vector2((step + 0.5) / 9.0, 0.35)))
		_shift.session.advance(0.5)
	_send_button(_board_point(Vector2(0.94, 0.35)), false)
	_near(_mass(), 100.0, "Движение мыши изменило нанесённый объём")
	_near(_shift.economy.expenses, 43.0, "Сцена не учла фактический расход")
	var state: Dictionary = _shift.preparation.model.draft(&"board_1")
	_expect(state.occupied_cells >= 8, "Движение не изменило распределение в сцене")
	var view: DraftView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView")
	var chicken: MultiMesh = (view.get_node("Filling/chicken") as MultiMeshInstance3D).multimesh
	_expect(view.visible and chicken.visible_instance_count > state.occupied_cells, "Визуальная начинка не разбита на кусочки")
	await _capture("distributed")
	point = _board_point(Vector2(0.5, 0.5))
	var before: float = _mass()
	for index: int in range(100):
		_send_button(point, true)
		_send_button(point, false)
	_shift.session.advance(1.0)
	_near(_mass(), before, "Частые клики создали мгновенные порции")
	for index: int in range(30):
		_send_button(point, true)
		_shift.session.advance(0.015)
		_send_button(point, false)
	_near(_mass() - before, 10.0, "Клики ускоряют расход относительно времени удержания")

	_send_button(point, true)
	before = _mass()
	_motion(Vector2(1050, 180)) # GUI прочитал движение: прежняя точка больше не активна.
	_shift.session.advance(1.0)
	_near(_mass(), before, "Над UI продолжается нанесение в старую точку")
	_motion(_shift._camera_rig.camera.unproject_position(Vector3(0, 2.3, -1.6)))
	_shift.session.advance(1.0)
	_near(_mass(), before, "Нанесение за пределами лаваша списало продукт")
	_motion(point)
	_shift.session.advance(0.45)
	_near(_mass() - before, 10.0, "Возврат на лаваш не возобновил удержание")
	await _click(_shift.receipt.get_node("ReceiptButton"))
	before = _mass()
	_shift.session.advance(1.0)
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	_shift.session.advance(1.0)
	_near(_mass(), before, "Чек или его закрытие продолжили старое нанесение")
	_send_button(point, true)
	_shift.session.pause()
	_shift.session.advance(100.0)
	_near(_mass(), before, "Пауза не остановила нанесение")
	_expect(not (_shift.get_node("Overlay/PreparationStatus") as Control).visible and not view.is_visible_in_tree(), "Пауза не скрыла заготовку или HUD")
	_shift.session.resume()
	_send_button(point, false)
	_shift.session.advance(1.0)
	_near(_mass(), before, "Продолжение добавило время паузы или старого жеста")
	await _click(_shift.receipt.get_node("ReceiptButton"))
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Cancel"))
	var expenses: float = _shift.economy.expenses
	_send_button(point, true)
	_shift.session.advance(1.0)
	_send_button(point, false)
	_near(_mass(), before, "Отменённый заказ принимает начинку")
	_expect(view.visible and _shift.economy.expenses == expenses, "Отмена убрала блюдо или вернула стоимость")
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Не выполнен повторный вход")
	await _settle()
	_shift = current_scene as ShiftController
	_expect(_shift.preparation.model.draft(&"board_1").is_empty() and _shift.economy.expenses == 0.0 and _shift.inventory.stock(&"chicken").remaining == 700.0, "Новая смена наследует заготовку или расходы")


func _open_working_scene() -> void:
	_expect(change_scene_to_file("res://game/shift/shift.tscn") == OK, "Не открылась кухня")
	await _settle()
	_shift = current_scene as ShiftController
	_shift.set_process(false)
	_shift.set_shortcuts_visible(true)
	await _click(_shift.receipt.get_node("ReceiptButton"))
	await _click(_shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
	await _click(_shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	var rig: KitchenCameraRig = _shift._camera_rig
	var initial_angle: Vector2 = rig._overview_drag
	var preview: MeshInstance3D = _shift.get_node("World/CarriedLavash")
	LavashDrag.begin(_shift, &"plain_lavash")
	var material := preview.material_override as StandardMaterial3D
	_expect(material != null and material.albedo_texture == preload("res://assets/textures/kitchen/flatbread.jpg"), "На листе в руке пропала текстура лаваша")
	_expect(preview.visible and _shift.interaction.dragging_lavash and _shift.economy.expenses == 0.0, "Взятый лист не виден или оплачен до укладки")
	var first_position: Vector3 = preview.global_position
	var board_point: Vector2 = LavashDrag.aim_at_board(_shift, 1)
	_motion(board_point)
	await process_frame
	_expect(preview.visible and not preview.global_position.is_equal_approx(first_position), "Лист не следует за курсором")
	_expect(_shift.preparation.model.draft(&"board_1").is_empty(), "Лист оказался на доске до отпускания")
	await _capture("carried-sheet")
	LavashDrag.button(_shift, Vector2(-10.0, -10.0), false)
	await _settle()
	_expect(not preview.visible and _shift.economy.expenses == 0.0, "Отпускание вне доски списало или не вернуло лист")
	LavashDrag.begin(_shift, &"cheese_lavash")
	_expect(preview.visible and material.albedo_texture != null, "При переносе сырного лаваша пропала текстура")
	_expect(preview.visible, "Сырный лист не взят перед паузой")
	_shift.session.pause()
	_expect(not preview.visible and _shift.inventory.stock(&"cheese_lavash").remaining == 8.0, "Пауза не вернула лист без расхода")
	_shift.session.resume()
	LavashDrag.button(_shift, LavashDrag.aim_at_board(_shift, 1), false)
	_expect(_shift.preparation.model.draft(&"board_1").is_empty(), "Старое отпускание сработало после паузы")
	await LavashDrag.drag(_shift, &"plain_lavash", 1)
	CameraLookSteps.drag(rig, (rig._overview_drag - initial_angle) * KitchenCameraRig.DRAG_PIXELS)
	await _settle()
	_expect(_shift.economy.expenses == 8.0 and not preview.visible and not _shift.preparation.model.draft(&"board_1").is_empty(), "Перенос не положил оплаченный лист")
	_send_button(_board_point(Vector2(0.5, 0.5)), true)
	_send_button(_board_point(Vector2(0.5, 0.5)), false)
	_expect(_shift.economy.expenses == 8.0, "Повторный клик второй раз оплатил лист")
	await _click_area(&"chicken")


func _ready_fixture() -> Fixture:
	var fixture := Fixture.new(_catalog)
	fixture.model.place_lavash(&"board_1", &"plain_lavash")
	return fixture


func _mass() -> float:
	return _shift.preparation.model.draft(&"board_1").meat_amount


func _board_point(uv: Vector2) -> Vector2:
	var board: Node3D = _shift.get_node("World/Kitchen/Stations/Board1")
	var camera: Camera3D = _shift.get_node("World/Kitchen/CameraRig").camera
	return camera.unproject_position(board.to_global(Vector3((uv.x - 0.5) * PreparationService.LAVASH_SIZE.x, 0.064, (uv.y - 0.5) * PreparationService.LAVASH_SIZE.y)))


func _click_area(id: StringName) -> void:
	for node: Node in _shift.get_node("World/Kitchen/Stations").get_children():
		if node is KitchenFocusArea and node.station_id == id:
			var rig: KitchenCameraRig = _shift._camera_rig
			var camera: Camera3D = rig.camera
			var pose: Transform3D = camera.global_transform
			var point: Vector2 = camera.unproject_position(node.global_position)
			_send_button(point, true)
			_send_button(point, false)
			await _settle()
			_expect(_shift.interaction.selected_ingredient_id == id, "Не выбран продукт %s" % id)
			_expect(rig.current_view == &"overview" and camera.global_transform.is_equal_approx(pose), "Выбор продукта изменил камеру")
			return
	_expect(false, "Нет контейнера %s" % id)


func _click(button: Button) -> void:
	_expect(button.is_visible_in_tree() and not button.disabled, "Недоступна кнопка %s" % button.name)
	_send_button(button.get_global_rect().get_center(), true)
	_send_button(button.get_global_rect().get_center(), false)
	await _settle()


func _send_button(point: Vector2, pressed: bool) -> void:
	_motion(point)
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_held = pressed
	root.push_input(event, true)


func _motion(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if _held else 0
	root.push_input(event, true)


func _settle() -> void:
	await process_frame
	await physics_frame
	await process_frame


func _capture(name: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--capture" not in args and "--capture-lavash" not in args:
		return
	var folder: String = "user://lavash-drag" if "--capture-lavash" in args else "res://docs/test_reports/t09"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(folder.path_join(name + ".png")) == OK, "Не сохранён снимок %s" % name)


func _near(actual: float, expected: float, message: String) -> void:
	_expect(absf(actual - expected) < 1e-8, "%s: %.10f вместо %.10f" % [message, actual, expected])


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
