extends "res://tests/integration/menu_generation_test.gd"

func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	var phone: OwnerPhone = shift.owner_phone
	expect(not phone._bubble.visible and not phone._shortcut.visible, "Телефон звонит до начала смены")
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	shift.session.advance(3.9)
	expect(not phone._shortcut.visible, "Первый звонок опередил расписание")
	shift.session.advance(0.2)
	expect(phone._ringing == 0 and phone._shortcut.visible and phone._ring.playing and not phone._bubble.visible, "Нет сигнала входящего звонка")
	shift.interaction.carrying_dish = true
	phone.refresh()
	expect(phone._shortcut.disabled and phone._shortcut.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Кнопка звонка перекрывает перенос шаурмы")
	shift.interaction.carrying_dish = false
	phone.refresh()
	await click(phone._shortcut)
	expect(phone._last_tip == 0 and phone._bubble.visible and phone._voice.playing and not phone._ring.playing
		and phone._text.text.contains("чек") and shift._camera_rig.current_view == &"phone", "Ответ не открыл ракурс телефона и подсказку")
	expect(phone._bubble.get_parent() == phone._station and phone._bubble.texture is ViewportTexture,
		"Подсказка не закреплена на телефоне как спрайт")
	var previous_pitch: float = phone._voice.pitch_scale

	# Пространственный звук подключается к микшеру на физическом тике.
	await physics_frame
	await physics_frame
	shift.session.pause()
	var elapsed: float = shift.session.shift_elapsed_seconds
	shift.session.advance(10.0)
	expect(shift.session.shift_elapsed_seconds == elapsed and not phone._bubble.visible and phone._voice.stream_paused,
		"Пауза не заморозила подсказку")
	shift.session.resume()
	expect(phone._bubble.visible and not phone._voice.stream_paused, "Подсказка не вернулась после паузы")
	shift.session.advance(OwnerPhone.HINT_SECONDS)
	expect(not phone._bubble.visible and not phone._voice.playing, "Подсказка не исчезла по таймеру")

	var station_point: Vector2 = shift._camera_rig.camera.unproject_position(phone._station.global_position)
	await physics_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = station_point
		event.global_position = station_point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	expect(phone._bubble.visible and phone._last_tip == 0 and phone._voice.pitch_scale == previous_pitch,
		"Нажатие на модель телефона не повторило последнюю подсказку")

	for index: int in range(1, OwnerPhone.CALLS.size()):
		var call: Dictionary = OwnerPhone.CALLS[index]
		var call_at: float = call.at
		shift.session.advance(call_at - shift.session.shift_elapsed_seconds)
		expect(phone._ringing == index and not phone._bubble.visible, "Очередной входящий звонок пропущен")
		shift.session.advance(OwnerPhone.RING_SECONDS + 0.1)
		expect(phone._last_tip == index and phone._bubble.visible and phone._text.text == call.text,
			"Автоответ показал неверную подсказку")
		expect(phone._text.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
			and phone._text.vertical_alignment == VERTICAL_ALIGNMENT_CENTER
			and phone._text.get_line_count() <= 3
			and phone._text.get_visible_line_count() == phone._text.get_line_count(),
			"Текст подсказки вышел за границы облачка или потерял выравнивание")
		expect(phone._voice.pitch_scale != previous_pitch and absf(phone._voice.pitch_scale - 1.0) <= 0.06,
			"Высота бормотания не меняется в заданных пределах")
		previous_pitch = phone._voice.pitch_scale

	shift.session.advance(140.0)
	expect(phone._ringing == -1 and not phone._bubble.visible and not phone._shortcut.visible, "Звонки повторяются в середине смены")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var second := current_scene as ShiftController
	second.set_process(false)
	second.session.start_shift()
	second.session.advance(20.0)
	expect(not second.owner_phone._first_shift and not second.owner_phone._bubble.visible
		and not second.owner_phone._shortcut.visible, "Подсказки автоматически звонят на повторной смене")
	if failures == 0:
		print("PASS: звонки владельца и подсказки (%d проверок)" % checks)
	await AudioTestCleanup.finish(self, 0 if failures == 0 else 1)
