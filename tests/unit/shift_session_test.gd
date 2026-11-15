extends SceneTree

const TIMING: ShiftTimingDefinition = preload("res://data/balance/shift_timing.tres")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_clock()
	_test_explicit_start()
	_test_boundaries()
	_test_large_step_and_frame_rates()
	_test_tutorial_and_return()
	_test_timing_data()
	if _failures == 0:
		print("PASS: время и состояния смены (%d проверок)" % _checks)
	quit(0 if _failures == 0 else 1)


func _test_clock() -> void:
	var clock := GameClock.new()
	_expect(clock.advance(20.0) == 0.0, "Остановленные часы не должны идти")
	_expect(not clock.pause(), "Нельзя поставить остановленные часы на паузу")
	_expect(clock.start(), "Часы не запустились")
	_expect(not clock.start(), "Повторный запуск должен быть отклонён")
	_expect(clock.advance(1.25) == 1.25, "Часы должны принимать игровое delta")
	_expect(clock.pause(), "Пауза часов не сработала")
	_expect(clock.advance(100.0) == 0.0 and clock.elapsed_seconds == 1.25, "Время на паузе изменилось")
	_expect(clock.resume(), "Продолжение часов не сработало")
	clock.advance(0.75)
	_expect(clock.elapsed_seconds == 2.0, "Пауза добавила прошедшее реальное время")
	clock.stop()
	_expect(clock.advance(5.0) == 0.0, "Остановленные часы приняли delta")
	clock.reset()
	_expect(clock.elapsed_seconds == 0.0 and not clock.running and not clock.paused, "Сброс часов неполный")


func _test_explicit_start() -> void:
	var model := ShiftSession.new(TIMING)
	_expect(model.phase == ShiftSession.Phase.MENU, "Начальная фаза должна быть MENU")
	_expect(not model.start_shift(), "Нельзя начать смену без подготовки")
	_expect(model.advance(600.0) == 0.0, "Время идёт в меню")
	_expect(model.prepare_shift(), "Подготовка смены не выполнена")
	_expect(model.phase == ShiftSession.Phase.READY, "Не установлена фаза READY")
	_expect(not model.pause(), "Нельзя поставить не начавшуюся смену на паузу")
	_expect(model.advance(600.0) == 0.0 and model.shift_elapsed_seconds == 0.0, "Таймер пошёл без кнопки начала")
	_expect(model.start_shift() and model.admission_open, "Начало смены не открывает рабочую фазу")
	model.advance(2.0)
	_expect(not model.start_shift() and model.shift_elapsed_seconds == 2.0, "Повторный старт сбрасывает время")
	_expect(model.pause() and not model.admission_open, "Пауза не блокирует симуляцию")
	_expect(not model.pause(), "Повторная пауза должна быть отклонена")
	_expect(model.advance(1000.0) == 0.0 and model.shift_elapsed_seconds == 2.0, "Прямая команда обошла паузу модели")
	_expect(model.resume() and model.admission_open, "Продолжение не восстанавливает смену")
	_expect(not model.resume(), "Повторное продолжение должно быть отклонено")
	for delta: float in [-1.0, 0.0, NAN, INF]:
		_expect(model.advance(delta) == 0.0 and model.shift_elapsed_seconds == 2.0, "Недопустимое delta изменило время: %s" % delta)


func _test_boundaries() -> void:
	var model := _working_session()
	var phases: Array[int] = []
	model.phase_changed.connect(func(phase: ShiftSession.Phase) -> void: phases.append(phase))
	model.advance(539.999)
	_expect(model.phase == ShiftSession.Phase.SHIFT and model.admission_open, "Приём закрылся раньше 540 секунд")
	model.advance(540.0 - model.shift_elapsed_seconds)
	_expect(model.phase == ShiftSession.Phase.CLOSING and not model.admission_open, "Приём не закрыт на 540 секундах")
	model.advance(0.001)
	_expect(phases == [ShiftSession.Phase.CLOSING], "Закрытие испускается повторно")
	_expect(model.pause(), "Пауза последней минуты не работает")
	_expect(model.advance(100.0) == 0.0, "На паузе пересечена граница завершения")
	model.resume()
	model.advance(599.999 - model.shift_elapsed_seconds)
	_expect(model.phase == ShiftSession.Phase.CLOSING, "Смена завершилась раньше 600 секунд")
	model.advance(600.0 - model.shift_elapsed_seconds)
	_expect(model.phase == ShiftSession.Phase.REPORT and model.shift_elapsed_seconds == 600.0, "Нет точного завершения на 600 секундах")
	_expect(not model.clock.running and not model.can_pause, "Симуляция не остановлена после завершения")
	_expect(model.advance(0.001) == 0.0 and model.shift_elapsed_seconds == 600.0, "Время продвинулось после отчёта")
	_expect(phases == [ShiftSession.Phase.CLOSING, ShiftSession.Phase.REPORT], "Порядок закрытия и отчёта нарушен")


func _test_large_step_and_frame_rates() -> void:
	var model := _working_session()
	var steps: Array[float] = []
	var phases: Array[int] = []
	model.simulation_advanced.connect(func(delta: float, _elapsed: float) -> void: steps.append(delta))
	model.phase_changed.connect(func(phase: ShiftSession.Phase) -> void: phases.append(phase))
	_expect(model.advance(1000.0) == 600.0, "Большое delta не ограничено концом смены")
	_expect(steps == [600.0], "Подписчики получили время после конца смены")
	_expect(phases == [ShiftSession.Phase.CLOSING, ShiftSession.Phase.REPORT], "Большой шаг пропустил переход фазы")
	var first := _working_session()
	var second := _working_session()
	for frame: int in range(60):
		first.advance(1.0)
	for frame: int in range(600):
		second.advance(0.1)
	_expect(is_equal_approx(first.shift_elapsed_seconds, second.shift_elapsed_seconds), "Время зависит от количества кадров")


func _test_tutorial_and_return() -> void:
	var model := ShiftSession.new(TIMING)
	_expect(model.begin_tutorial(), "Нельзя войти в состояние обучения")
	model.advance(1000.0)
	_expect(model.phase == ShiftSession.Phase.TUTORIAL and model.clock.elapsed_seconds == 1000.0, "Учебная симуляция остановилась на границе смены")
	_expect(model.shift_elapsed_seconds == 0.0, "Обучение расходует время смены")
	_expect(model.pause() and model.advance(10.0) == 0.0, "Учебная пауза не останавливает симуляцию")
	model.resume()
	_expect(model.finish_tutorial() and model.clock.elapsed_seconds == 0.0, "После обучения часы не сброшены")
	_expect(model.start_shift(), "Обучение не передаёт управление началу смены")
	model.advance(1.0)
	model.pause()
	model.return_to_menu()
	_expect(model.phase == ShiftSession.Phase.MENU and not model.clock.paused, "Возврат в меню сохраняет паузу")
	_expect(model.prepare_shift() and model.start_shift() and model.shift_elapsed_seconds == 0.0, "Новая смена сохраняет старое время")


func _test_timing_data() -> void:
	_expect(TIMING.validation_errors().is_empty(), "Некорректны данные времени")
	_expect(TIMING.close_after.value == 540.0 and TIMING.finish_after.value == 600.0, "Утверждённые границы не перенесены из дизайна")
	_expect(TIMING.close_after.status == "approved" and TIMING.finish_after.status == "approved", "Неверный статус границ")
	var bad := TIMING.duplicate(true) as ShiftTimingDefinition
	bad.close_after.value = bad.finish_after.value
	_expect(not bad.validation_errors().is_empty(), "Закрытие не может совпадать с завершением")
	bad = TIMING.duplicate(true) as ShiftTimingDefinition
	bad.finish_after.value = NAN
	_expect(not bad.validation_errors().is_empty(), "Неконечная длительность не отклонена")
	_expect(TIMING.validation_errors().is_empty(), "Негативные пробы изменили исходное время")


func _working_session() -> ShiftSession:
	var model := ShiftSession.new(TIMING)
	model.prepare_shift()
	model.start_shift()
	return model


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
