extends "res://tests/integration/menu_generation_test.gd"

func run() -> void:
	var path := "user://sound_test.cfg"
	expect(SoundSettings.save_volume(0.23, path) == OK and is_equal_approx(SoundSettings.load_volume(path), 0.23), "Громкость не сохраняется на диск")
	expect(SoundSettings.save_volume(NAN, path) == ERR_INVALID_PARAMETER, "Некорректная громкость сохранена")
	SoundSettings.apply(0.0)
	expect(AudioServer.is_bus_mute(0), "Нулевая громкость не выключает звук")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	for cycle: int in range(3):
		var shift := current_scene as ShiftController
		shift.set_process(false)
		expect(shift.session.phase == ShiftSession.Phase.READY and shift.session.shift_elapsed_seconds == 0.0 and not paused, "Смена запущена без подтверждения")
		expect(shift.fulfillment.all_dishes().is_empty() and shift.orders.snapshots().is_empty() and shift.economy.entries().is_empty(), "Блюда, номера или деньги пережили повтор")
		expect(not shift.preparation.model.dirt.has_residue and shift.preparation.model.recycling.charges == 3 and shift.phone.model.events().is_empty(), "Загрязнение, заряды или звонок пережили повтор")
		expect(shift.inventory.stock(&"chicken").remaining == 700.0, "Запас не восстановлен")
		await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
		expect(shift.queue.active().size() == 1 and shift.orders.snapshot(&"1").state == "active", "Первый гость/номер дублируется")
		shift.orders.bind_board(&"1", &"board_1")
		shift.preparation.model.place_lavash(&"board_1", &"plain_lavash")
		shift.preparation.model.apply_meat(&"dirty", &"board_1", Vector2(0.5, 0.5), 1.0)
		shift.preparation.model.dirt.deposit(&"chicken", 5.0, Vector3.ZERO)
		shift.preparation.model.dirt.collect(Vector3.ZERO, 5.0)
		shift.preparation.model.recycling.recycle()
		shift.session.advance(600.0)
		expect(shift.economy.expenses > 0.0 and shift.preparation.model.recycling.charges == 2 and shift.phone.model.events().size() > 0, "Повтор проверен на чистой сцене вместо загрязнённой")
		if cycle < 2:
			await click(shift.report.get_node("ReplayButton"))
			expect(shift.report.has_node("RunChoice"), "Повтор не предлагает режим")
			await click(shift.report.get_node("RunChoice").find_child("Direct", true, false))
		else:
			await click(shift.report.get_node("MenuButton"))
	var main: Control = current_scene
	expect(main.scene_file_path == "res://game/ui/main_menu.tscn" and main.has_node("Center/Menu/Volume"), "Меню/настройки недоступны")
	await click(main.get_node("Center/Menu/TutorialButton"))
	expect(current_scene.scene_file_path == "res://game/tutorial/tutorial.tscn", "Выбор обучения не открывает временный экран")
	if failures == 0: print("PASS: повтор смены и настройки (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)
