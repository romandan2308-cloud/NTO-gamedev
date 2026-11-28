extends "res://tests/integration/menu_generation_test.gd"

const Folding = preload("res://tests/support/folding_steps.gd")


func run() -> void:
	var good_service: Dictionary = ReportModel.reactions({"profit": -100.0, "service_rating": 90.0})
	var good_money: Dictionary = ReportModel.reactions({"profit": 3000.0, "service_rating": 20.0})
	expect(good_service.money == ReportModel.RULES.lines.money_low and good_service.service == ReportModel.RULES.lines.service_high, "Реакции объединены в общую оценку")
	expect(good_money.money == ReportModel.RULES.lines.money_high and good_money.service == ReportModel.RULES.lines.service_low, "Прибыль заменила обслуживание")
	expect(ReportModel.reactions({"profit": 0.0, "service_rating": null}).service.contains("Недостаточно"), "Пустая смена получила реакцию о гостях")
	var sample: Dictionary = ReportModel.ratings({"service_rating": 80.0, "profit": ReportModel.RULES.high_profit * 0.5, "expenses": 80.0, "breakdown": {"served": 60.0}})
	expect(sample.Service == 80.0 and sample.Earnings == 50.0 and sample.Expenses == 75.0, "Оценки не соответствуют данным смены")
	expect(is_equal_approx(sample.Overall, (80.0 + 50.0 + 75.0) / 3.0), "У общего результата неравные веса")
	var empty: Dictionary = ReportModel.ratings({"service_rating": null, "profit": 0.0, "expenses": 0.0, "breakdown": {"served": 0.0}})
	expect(empty == {&"Service": 0.0, &"Earnings": 0.0, &"Expenses": 0.0, &"Overall": 0.0}, "Пустая смена заполнила какую-то шкалу")
	var loss: Dictionary = ReportModel.ratings({"service_rating": 20.0, "profit": -5.0, "expenses": 50.0, "breakdown": {"served": 0.0}})
	expect(loss.Earnings == 0.0 and loss.Expenses == 0.0 and is_equal_approx(loss.Overall, 20.0 / 3.0), "Убыток или отходы увеличили оценку")

	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.session.start_shift()
	shift.session.advance(shift.queue.rules.approach_seconds)
	var order: Dictionary = shift.orders.snapshot(&"1")
	var prep: PreparationService = shift.preparation.model
	for line: Dictionary in order.lines:
		if not prep.can_apply(line.id):
			prep.place_lavash(&"board_1", line.id)
	for line: Dictionary in order.lines:
		if prep.can_apply(line.id):
			var source: Dictionary = prep.source(line.id)
			prep.apply_ingredient(line.id, &"board_1", line.id, Vector2(0.5, 0.5), line.amount / source.rate)
	Folding.complete(shift.fulfillment, &"1")
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"grill_1")
	shift.session.advance(shift.fulfillment.dish(&"1").heat_target)
	shift.fulfillment.pickup(&"1")
	expect(shift.fulfillment.deliver_held(&"delivery_1"), "Отчёт проверяется без оплаченного заказа")
	prep.spill(&"test:waste", &"chicken", Vector3(0, 1.03, 1.42), 0.6)
	shift.session.advance(600.0)
	await process_frame
	expect(shift.report.visible and paused, "Отчёт не открыт при остановленной кухне")
	var live: Dictionary = ReportModel.ratings(shift.summary.snapshot())
	expect(live.Service > 0.0 and live.Earnings > 0.0 and live.Expenses > 0.0 and live.Expenses < 100.0, "Проверка не создала разные показатели")
	for id: StringName in live:
		var bar := shift.report.find_child(String(id) + "Bar", true, false) as ProgressBar
		expect(bar != null and not bar.show_percentage and is_equal_approx(bar.value, live[id]), "Нет шкалы без чисел для " + String(id))
	await click(shift.report.get_node("Frame/Layout/Footer/DetailsButton"))
	var reasons: Label = shift.report.find_child("Reasons", true, false)
	expect(reasons.is_visible_in_tree() and not reasons.text.contains("−"), "«Причины оценок» показывают баллы или скрыты")
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/test_reports/t29"))
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("res://docs/test_reports/t29/report.png") == OK, "Кадр отчёта не записан")
	await click(shift.report.get_node("Frame/Layout/Footer/MenuButton"))
	expect(not paused and current_scene.scene_file_path == "res://game/ui/main_menu.tscn", "Отчёт не возвращает в меню")
	if failures == 0:
		print("PASS: отчёт и независимые оценки (%d проверок)" % checks)
	await AudioTestCleanup.finish(self, 0 if failures == 0 else 1)
