extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	var f := _ready_fixture()
	f.model.apply_meat(&"pile", &"board_1", Vector2(0.5, 0.5), 4.5)
	_near(f.model.draft(&"board_1").geometry.max_height, 0.4, "Высота должна соответствовать объёму")
	_expect(f.model.draft(&"board_1").geometry.untidy, "Высокая кучка не обнаружена")
	var entries: int = f.economy.entries().size()
	_near(f.model.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.3, 0.5), 30.0), 30.0, "Лопатка не перенесла первую часть")
	f.model.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.7, 0.5), 30.0)
	_expect(not f.model.draft(&"board_1").geometry.untidy, "Разровненная кучка осталась неаккуратной")
	_near(f.model.draft(&"board_1").meat_amount, 100.0, "Перемещение потеряло начинку")
	_expect(f.economy.entries().size() == entries and f.economy.expenses == 43.0 and f.inventory.stock(&"chicken").remaining == 600.0, "Лопатка повторно списала продукты")
	f.model.remove_filling(&"board_1", Vector2(0.3, 0.5), 10.0)
	_expect(f.model.draft(&"board_1").meat_amount == 90.0 and f.model.draft(&"board_1").waste_amount == 10.0 and f.economy.expenses == 43.0, "Удаление вернуло расходы/потеряло отходы")
	var copy: Dictionary = f.model.draft(&"board_1")
	copy.cells[0] = 999.0
	copy.geometry.untidy = true
	_expect(not f.model.draft(&"board_1").geometry.untidy, "Снимок изменил геометрию")
	f.model.move_filling(&"board_1", Vector2(0.3, 0.5), Vector2(0.01, 0.5), 10.0)
	_expect(f.model.draft(&"board_1").geometry.untidy, "Начинка у края не учтена")
	f.model.move_filling(&"board_1", Vector2(0.01, 0.5), Vector2(0.3, 0.5), 10.0)
	var flow := OrderFulfillmentService.new(f.orders, f.model, f.economy, _catalog)
	_expect(Folding.complete(flow, &"1") and not flow.dish(&"1").untidy_fold, "Исправление не сняло штраф перед сгибом")
	_expect(f.model.remove_filling(&"board_1", Vector2(0.5, 0.5), 10.0) == 0.0, "Свёрнутое блюдо редактируется")
	var high := _ready_fixture()
	high.model.apply_meat(&"high", &"board_1", Vector2(0.5, 0.5), 4.5)
	var high_flow := OrderFulfillmentService.new(high.orders, high.model, high.economy, _catalog)
	Folding.complete(high_flow, &"1")
	Carrying.move(high_flow, &"1", &"grill_1")
	high_flow.advance(20.0, high_flow.elapsed + 20.0)
	Carrying.move(high_flow, &"1", &"delivery_1")
	_expect(high_flow.serve(&"1") and high_flow.result(&"1").penalties[&"folding"] == 10.0, "Геометрия не дошла до оценки")
	await _open_working_scene()
	# Repeated clicks use the same projection while the pieces settle.
	_shift._camera_rig.set_process(false)
	var center: Vector2 = _board_point(Vector2(0.5, 0.5))
	_send_button(center, true)
	_shift.session.advance(4.5)
	_send_button(center, false)
	await _test_drop()
	await _capture_geometry("pile")
	_expect(not _shift.has_node("Overlay/PreparationStatus/Tools/Spatula"), "Кнопка лопатки осталась в панели сборки")
	var move_filling := InputEventKey.new()
	move_filling.physical_keycode = KEY_S
	move_filling.pressed = true
	root.push_input(move_filling, true)
	_send_button(center, true)
	_motion(_board_point(Vector2(0.3, 0.5)))
	_shift.session.advance(0.5)
	_send_button(_board_point(Vector2(0.3, 0.5)), false)
	_send_button(center, true)
	_motion(_board_point(Vector2(0.7, 0.5)))
	_shift.session.advance(0.5)
	_send_button(_board_point(Vector2(0.7, 0.5)), false)
	_expect(not _shift.preparation.model.draft(&"board_1").geometry.untidy and _shift.economy.expenses == 43.0, "Настоящая лопатка не разровняла кучку без оплаты")
	await _capture_geometry("flat")
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/RemoveMode"))
	_send_button(center, true)
	_shift.session.advance(0.25)
	_send_button(center, false)
	_near(_mass(), 85.0, "Лопатка в отходы не удалила реальный объём")
	_expect(_shift.economy.expenses == 43.0, "Удаление в сцене вернуло деньги")
	await _capture_geometry("removed")
	await _test_overfilled_dish(center)
	if _failures == 0:
		print("PASS: геометрия начинки и лопатка (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_drop() -> void:
	var filling: FillingView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView/Filling")
	var pieces: Dictionary = filling._pieces.get(&"chicken", {})
	_expect(pieces.size() > 12 and pieces.size() <= FillingView.MAX_PIECES, "Одна полная порция не рассыпалась на отдельные кусочки")
	if pieces.is_empty():
		return
	var piece: FillingView.Piece = pieces.values()[0]
	var start: Vector3 = piece.transform().origin
	var target: Vector3 = piece.center
	_expect(start.y > target.y + 0.20 and filling.is_physics_processing(), "Кусочки появились на лаваше без падения")
	_expect(piece.size.y <= IngredientPalette.piece_size(&"chicken").y * FillingView.PIECE_SCALE, "Кучка растянула сам кусочек")
	var destinations: Array[Vector2] = []
	var widest: float = 0.0
	for crumb: FillingView.Piece in pieces.values():
		widest = maxf(widest, crumb.size.x)
		var landing := Vector2(crumb.center.x, crumb.center.z)
		destinations.append(landing)
		var radius: Vector2 = filling._footprint_radius(crumb)
		_expect(absf(landing.x) + radius.x <= PreparationService.LAVASH_SIZE.x * 0.5 + 0.0001
			and absf(landing.y) + radius.y <= PreparationService.LAVASH_SIZE.y * 0.5 + 0.0001,
			"Кусочек осел за пределами листа")
	_expect(destinations[0].distance_to(destinations[1]) > 0.02, "Кусочки приземляются в одну точку")
	_expect(widest > 0.112, "Кусочки мяса остались прежнего размера")
	_expect(filling.settled_top > 0.12 and destinations.any(func(point: Vector2) -> bool: return absf(point.x) > FillingView.CELL_SIZE.x * 0.5), "Горка не растёт в высоту или не распространяется по лавашу")
	_shift.preparation.sync_views()
	_expect(piece.transform().origin.is_equal_approx(start), "Обновление сцены заново запустило падение")
	var paused_at: float = piece.elapsed
	_shift.session.pause()
	await physics_frame
	await physics_frame
	_expect(piece.elapsed == paused_at, "Падение продолжается в паузе")
	_shift.session.resume()
	for frame: int in range(8):
		await physics_frame
	_expect(piece.transform().origin.y < start.y - 0.03, "Тяжесть не опускает кусочек")
	await _capture_filling("air")
	for frame: int in range(30):
		await physics_frame
	_expect(not filling.is_physics_processing() and filling._airborne.is_empty(), "Падение не завершилось")
	_expect(piece.transform().origin.is_equal_approx(target), "Кусочек не осел на своей высоте")
	# Check the contact and rebound at exact times, independent of sampling rate.
	var settled_at: float = piece.elapsed
	piece.elapsed = piece.fall_time
	var contact: Vector3 = piece.transform().origin
	piece.elapsed += piece.bounce_time * 0.5
	var rebound: Vector3 = piece.transform().origin
	piece.elapsed = settled_at
	_expect(is_equal_approx(contact.y, target.y) and rebound.y > contact.y and rebound.y < contact.y + 0.03,
		"После контакта нет небольшого отскока")
	_expect(Vector2(contact.x, contact.z).distance_to(Vector2(target.x, target.z)) > 0.002,
		"Кусочек не сместился в сторону после контакта")
	await _capture_filling("settled")


func _capture_filling(id: String) -> void:
	if "--capture-filling" not in OS.get_cmdline_user_args():
		return
	if DisplayServer.get_name() == "headless":
		_expect(false, "Для снимков падения нужен реальный рендерер")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://filling-physics"))
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("user://filling-physics/%s.png" % id) == OK, "Снимок падения не записан")


func _test_overfilled_dish(center: Vector2) -> void:
	await _click_area(&"chicken")
	_send_button(center, true)
	_shift.session.advance(27.0)
	_send_button(center, false)
	_near(_mass(), 685.0, "Ограничение размера кучки изменило расход")
	var view: DraftView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView")
	var filling: FillingView = view.get_node("Filling")
	_expect(filling.settled_top < 0.48 and _shift.preparation.model.draft(&"board_1").geometry.untidy,
		"Переполненная точка вытянула столб или потеряла оценку геометрии")
	var model: PreparationService = _shift.preparation.model
	model.apply_ingredient(&"test:mixed", &"board_1", &"cucumber", Vector2(0.5, 0.5), 4.5)
	model.apply_ingredient(&"test:sauce", &"board_1", &"basic_sauce", Vector2(0.5, 0.5), 1.0)
	_shift.preparation.sync_views()
	_expect(not filling._pieces.get(&"cucumber", {}).is_empty(), "Мясо вытеснило добавку из переполненной ячейки")
	var sauce: MultiMeshInstance3D = filling.get_node("basic_sauce")
	_expect(sauce.multimesh.visible_instance_count == 1 and not filling._pieces.has(&"basic_sauce"),
		"Соус перестал отображаться тонким слоем")
	var id: StringName = _shift.fulfillment.dish(&"1").id
	_expect(_shift.fulfillment.pickup(&"1") and _shift.fulfillment.release_held(Vector3(0, 1.7, 2.95)),
		"Нельзя отпустить несвёрнутую заготовку")
	_shift.preparation.sync_views()
	var body: FallingDishBody = _shift.falls._bodies.get(id)
	_expect(body != null and view.get_parent() == body and filling._airborne.is_empty(),
		"Кусочки остались в воздухе при переносе заготовки")
	if body == null:
		return
	var shapes: Array[Node] = body.find_children("*", "CollisionShape3D", false, false)
	_expect(shapes.size() == 1, "Падающая заготовка не получила коллайдер")
	if shapes.size() != 1:
		return
	var collision: CollisionShape3D = shapes[0]
	var shape: BoxShape3D = collision.shape
	_near(collision.position.y + shape.size.y * 0.5, view.filling_top(), "Коллайдер не совпадает с видимой высотой начинки")


func _capture_geometry(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t12"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t12/%s.png" % id) == OK, "Снимок T12 не записан")
