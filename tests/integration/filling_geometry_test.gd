extends "res://tests/integration/preparation_test.gd"


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self,1))
	_catalog = GameDataCatalog.load_checked().catalog
	var f := _ready_fixture()
	f.model.apply_meat(&"pile", &"board_1", Vector2(0.5, 0.5), 3.0)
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
	high.model.apply_meat(&"high", &"board_1", Vector2(0.5, 0.5), 3.0)
	var high_flow := OrderFulfillmentService.new(high.orders, high.model, high.economy, _catalog)
	Folding.complete(high_flow, &"1")
	Carrying.move(high_flow, &"1", &"grill_1")
	high_flow.advance(20.0, high_flow.elapsed + 20.0)
	Carrying.move(high_flow, &"1", &"delivery_1")
	_expect(high_flow.serve(&"1") and high_flow.result(&"1").penalties[&"folding"] == 10.0, "Геометрия не дошла до оценки")
	await _open_working_scene()
	var center: Vector2 = _board_point(Vector2(0.5, 0.5))
	_send_button(center, true)
	_shift.session.advance(3.0)
	_send_button(center, false)
	await _capture_geometry("pile")
	await _click(_shift.get_node("Overlay/PreparationStatus/Tools/Spatula"))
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
	if _failures == 0:
		print("PASS: геометрия начинки и лопатка (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _capture_geometry(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t12"))
	await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png("res://docs/test_reports/t12/%s.png" % id) == OK, "Снимок T12 не записан")
