extends "res://tests/integration/menu_generation_test.gd"
func run() -> void:
	var by_orders := PhoneService.new()
	by_orders.advance(100.0, 3)
	expect(by_orders.state == &"ringing" and by_orders.triggered_at == 100.0, "Третья выдача не вызывает звонок")
	expect(by_orders.answer(100.0) and not by_orders.answer(100.0), "Ответ не защищён от повтора")
	by_orders.advance(400.0, 10)
	expect(by_orders.events().size() == 3 and by_orders.state == &"complete", "Звонок повторяется")
	var clock := PhoneService.new()
	clock.advance(299.99, 2)
	expect(clock.state == &"idle", "Ранний звонок")
	clock.advance(300.0, 3)
	expect(clock.events().size() == 1, "Совпадение триггеров удвоило событие")
	clock.advance(315.0, 3)
	expect(clock.state == &"talking" and clock.delivery_status == "Поставка после закрытия", "Нет автоответа/статуса")
	var tutorial := PhoneService.new()
	tutorial.advance(400.0, 10, false)
	expect(tutorial.state == &"idle", "Учебные выдачи запустили звонок")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.set_shortcuts_visible(true)
	await process_frame
	await process_frame
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	shift.session.advance(300.0)
	expect(shift.phone.model.state == &"ringing", "В игре нет звонка по времени")
	await click(shift.get_node("Overlay/PhoneButton"))
	expect(shift.phone.model.state == &"talking" and shift.get_node("Overlay/PhoneSubtitles").visible, "Ответ мышью не показывает субтитры")
	var elapsed: float = shift.session.shift_elapsed_seconds
	shift.session.advance(1.0)
	expect(shift.session.shift_elapsed_seconds > elapsed and not shift.session.clock.paused, "Разговор остановил симуляцию")
	shift.phone._sound.stop()
	shift.phone._sound.stream = null
	await process_frame
	if failures == 0: print("PASS: телефон и задержка поставки (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
