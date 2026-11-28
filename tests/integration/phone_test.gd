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
	expect(shift.phone._sound.stream == PhoneController.RING, "Оповещение о звонке заменено сообщением")
	await click(shift.get_node("Overlay/PhoneButton"))
	expect(shift.phone.model.state == &"talking" and shift.get_node("Overlay/PhoneSubtitles").visible, "Ответ мышью не показывает субтитры")
	var clip := PhoneService.RULES.supplier_audio as AudioStreamMP3
	expect(clip != null and clip.resource_path == "res://assets/audio/supplier-delay.mp3" and not clip.loop
		and shift.phone._sound.stream == clip and shift.phone._sound.playing, "При ответе не играет приложенный MP3")
	expect(shift.phone._label.text == "Поставка после закрытия", "Звук заменил и статус поставки")
	var elapsed: float = shift.session.shift_elapsed_seconds
	shift.session.advance(1.0)
	expect(shift.session.shift_elapsed_seconds > elapsed and not shift.session.clock.paused, "Разговор остановил симуляцию")
	shift.phone._sound.stop()
	shift.phone._sound.stream = null
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	shift = current_scene as ShiftController
	shift.set_process(false)
	shift.session.start_shift()
	shift.session.advance(PhoneService.RULES.trigger_seconds + PhoneService.RULES.auto_answer_seconds)
	expect(shift.phone.model.state == &"talking" and shift.phone._sound.stream == clip and shift.phone._sound.playing, "Автоответ не включил запись поставщика")
	shift.session.pause()
	expect(shift.phone._sound.stream_paused, "Запись поставщика играет на паузе")
	shift.session.resume()
	shift.session.advance(clip.get_length() - 0.1)
	expect(shift.phone.model.state == &"talking", "Статус разговора закончился раньше записи")
	shift.session.advance(0.2)
	expect(shift.phone.model.state == &"complete", "Длительность разговора не совпадает с записью")
	shift.session.advance(600.0)
	expect(not shift.phone._sound.playing, "Запись слышна после закрытия смены")
	await process_frame
	if failures == 0: print("PASS: телефон и задержка поставки (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
