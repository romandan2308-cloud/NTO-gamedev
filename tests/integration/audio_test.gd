extends "res://tests/integration/menu_generation_test.gd"
func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.set_shortcuts_visible(true)
	await process_frame
	await process_frame
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	var button_audio: AudioStreamPlayer = root.get_node("ButtonAudio")
	expect(button_audio.stream == preload("res://assets/audio/ui-click.mp3") and button_audio.playing, "Кнопка не воспроизвела приложенный звук")
	expect(shift.audio.players[&"rain"].playing and shift.audio.players[&"music"].playing,"Нет дождя/музыки")
	var music: AudioStreamPlayer = shift.audio.players[&"music"]
	var track := music.stream as AudioStreamMP3
	expect(track == preload("res://assets/audio/alexander-nakarada-bye-bye-brain.mp3") and track.loop, "Не подключён зацикленный фоновый трек")
	var near_end: float = music.stream.get_length() - 0.65
	music.seek(near_end)
	await create_timer(0.18).timeout
	expect(music.get_playback_position() >= near_end - 0.10, "Проверка не дошла до конца фонового трека")
	await create_timer(0.85).timeout
	expect(music.playing and music.get_playback_position() < 2.0, "Фоновый трек не начался заново")
	shift.session.advance(shift.queue.rules.approach_seconds)
	shift.preparation.model.place_lavash(&"board_1",&"plain_lavash")
	shift.preparation.model.apply_meat(&"audio:meat",&"board_1",Vector2(0.5,0.5),3.0)
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		shift.fulfillment.fold_edge(&"1",edge)
		shift.session.advance(DishModel.GEOMETRY.fold_seconds)
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.release_held(Vector3(0,1.0,2.0))
	var sequence: int = shift.fulfillment.dish(&"1").fall_sequence
	expect(shift.fulfillment.register_fall(&"1",sequence) and shift.audio.players[&"fall"].playing,"Падение не озвучено")
	expect(not shift.fulfillment.register_fall(&"1",sequence),"Повторный контакт озвучивает второе падение")
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"grill_1")
	shift.session.advance(shift.fulfillment.dish(&"1").heat_target)
	expect(shift.grill._sizzle.playing and shift.grill._sound.playing and shift.get_node("World/Kitchen/CameraRig").current_view == &"overview" and not shift.grill._panel.visible,"Сигнал гриля не работает в общем виде/вынесена шкала")
	shift.session.pause()
	expect(shift.audio.players[&"rain"].stream_paused and shift.audio.players[&"music"].stream_paused and shift.grill._sound.stream_paused and shift.grill._sizzle.stream_paused,"Пауза не останавливает звук")
	shift.session.resume()
	expect(not shift.audio.players[&"rain"].stream_paused and not shift.grill._sound.stream_paused,"Звук не возобновляется")
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"delivery_1")
	shift.grill.refresh()
	expect(not shift.grill._sizzle.playing, "Жарка звучит на пустом гриле")
	expect(shift.fulfillment.serve(&"1") and shift.audio.players[&"serve"].playing,"Выдача не озвучена")
	expect(not shift.fulfillment.serve(&"1"),"Повторная выдача повторяет оплату/сигнал")
	shift.session.advance(300.0-shift.session.clock.elapsed_seconds)
	await click(shift.get_node("Overlay/PhoneButton"))
	expect(shift.get_node("Overlay/PhoneSubtitles").visible,"Не показан текст поставщика")
	shift.session.advance(300.0)
	await process_frame
	expect(shift.audio.players[&"closing"].playing and not shift.audio.players[&"music"].playing and shift.report.visible,"Сигнал закрытия или отчёт отсутствует")
	await click(shift.report.get_node("MenuButton"))
	TutorialController.checkpoint = 1
	change_scene_to_file("res://game/tutorial/tutorial.tscn")
	await process_frame
	await process_frame
	var tutorial := current_scene as TutorialController
	tutorial.set_process(false)
	expect(tutorial.explaining and paused and tutorial._lesson.is_visible_in_tree() and tutorial.audio.players[&"rain"].stream_paused,"Объяснение не показано при остановленной кухне")
	await click(tutorial._continue)
	expect(not tutorial._lesson.is_visible_in_tree() and not paused,"Текст объяснения остался поверх действия")
	tutorial._on_back_pressed()
	await process_frame
	await process_frame
	await create_timer(0.12).timeout
	if failures == 0: print("PASS: звук субтитры и пауза (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
