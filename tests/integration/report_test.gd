extends "res://tests/integration/menu_generation_test.gd"
func run() -> void:
	var good_service: Dictionary = ReportModel.reactions({"profit": -100.0, "service_rating": 90.0})
	var good_money: Dictionary = ReportModel.reactions({"profit": 3000.0, "service_rating": 20.0})
	expect(good_service.money == ReportModel.RULES.lines.money_low and good_service.service == ReportModel.RULES.lines.service_high, "Реакции объединены в общую оценку")
	expect(good_money.money == ReportModel.RULES.lines.money_high and good_money.service == ReportModel.RULES.lines.service_low, "Прибыль заменила обслуживание")
	expect(ReportModel.reactions({"profit": 0.0, "service_rating": null}).service.contains("Недостаточно"), "Пустая смена получила оценку/деление на ноль")
	expect(not ReportModel.reactions({"profit":0.0,"service_rating":null}).money.contains("в плюсе"), "Нулевой итог назван положительной прибылью")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.session.start_shift()
	shift.session.advance(600.0)
	await process_frame
	expect(shift.report.visible and paused, "Отчёт не открыт при остановленной кухне")
	var label: Label = shift.report.find_child("Summary", true, false)
	expect(label.text.contains("ФИНАНСЫ") and label.text.contains("ОБСЛУЖИВАНИЕ") and label.text.contains("не вычитается повторно"), "Нет раздельных блоков/расшифровки")
	expect(shift.report.find_child("Owner", true, false).text.contains("О гостях"), "Нет двух реакций владельца")
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t29"))
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("res://docs/test_reports/t29/report.png") == OK, "Кадр отчёта не записан")
	await click(shift.report.get_node("MenuButton"))
	expect(not paused and current_scene.scene_file_path == "res://game/ui/main_menu.tscn", "Отчёт не возвращает в меню")
	if failures == 0: print("PASS: отчёт и независимые оценки (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
