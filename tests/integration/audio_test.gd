extends "res://tests/integration/menu_generation_test.gd"
func run() -> void:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	expect(shift.audio.players[&"rain"].playing and shift.audio.players[&"music"].playing,"Нет дождя/музыки")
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
	expect(shift.grill._sound.playing and shift.get_node("World/Kitchen/CameraRig").current_view == &"overview" and not shift.grill._panel.visible,"Сигнал гриля не работает в общем виде/вынесена шкала")
	shift.session.pause()
	expect(shift.audio.players[&"rain"].stream_paused and shift.audio.players[&"music"].stream_paused and shift.grill._sound.stream_paused,"Пауза не останавливает звук")
	shift.session.resume()
	expect(not shift.audio.players[&"rain"].stream_paused and not shift.grill._sound.stream_paused,"Звук не возобновляется")
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"delivery_1")
	expect(shift.fulfillment.serve(&"1") and shift.audio.players[&"serve"].playing,"Выдача не озвучена")
	expect(not shift.fulfillment.serve(&"1"),"Повторная выдача повторяет оплату/сигнал")
	shift.session.advance(300.0-shift.session.clock.elapsed_seconds)
	await click(shift.get_node("Overlay/PhoneButton"))
	expect(shift.phone._voice.playing and shift.get_node("Overlay/PhoneSubtitles").visible,"Речь поставщика не сопровождается субтитрами")
	shift.session.advance(300.0)
	await process_frame
	expect(shift.audio.players[&"closing"].playing and not shift.audio.players[&"music"].playing and shift.audio._voice_queue.size() == 2,"Закрытие/две оценки владельца не озвучены")
	await click(shift.report.get_node("MenuButton"))
	TutorialController.checkpoint = 1
	change_scene_to_file("res://game/tutorial/tutorial.tscn")
	await process_frame
	await process_frame
	var tutorial := current_scene as TutorialController
	tutorial.set_process(false)
	expect(tutorial.explaining and paused and tutorial._explanation_voice.playing and tutorial.audio.players[&"rain"].stream_paused,"Объяснение не озвучено при остановленной кухне")
	await click(tutorial._continue)
	expect(not tutorial._explanation_voice.playing and not paused,"Речь продолжилась поверх действия")
	tutorial._on_back_pressed()
	await process_frame
	await process_frame
	await create_timer(0.12).timeout
	if failures == 0: print("PASS: звук субтитры и пауза (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
