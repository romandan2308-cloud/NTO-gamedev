extends SceneTree

const Model = preload("res://game/orders/satisfaction_model.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_composition()
	_test_quantity()
	_test_categories()
	_test_order_of_operations()
	_test_invalid_and_isolation()
	if _failures == 0:
		print("PASS: довольство и причины оценки (%d проверок)" % _checks)
	quit(0 if _failures == 0 else 1)


func _sample() -> Model.Sample:
	var sample := Model.Sample.new()
	sample.expected = {&"chicken": 100.0, &"plain_lavash": 1.0, &"cucumber": 30.0, &"carrot": 30.0, &"basic_sauce": 20.0}
	sample.actual = sample.expected.duplicate()
	sample.categories = {&"chicken": &"meat", &"beef": &"meat", &"plain_lavash": &"lavash", &"cheese_lavash": &"lavash", &"cucumber": &"addon", &"carrot": &"addon", &"fries": &"addon", &"basic_sauce": &"sauce", &"garlic_sauce": &"sauce"}
	return sample


func _test_composition() -> void:
	var sample: Model.Sample = _sample()
	var result: Model.Result = Model.evaluate(sample)
	_expect(result.is_valid() and result.score == 100 and result.success and result.reasons.is_empty(), "Идеальное блюдо не получило 100 без причин")
	sample.seconds_after_ready = 1e-12
	_expect(Model.evaluate(sample).reasons.is_empty(), "Погрешность часов создала штраф за лишнюю поджарку")
	sample.seconds_after_ready = 0.0
	sample.actual.erase(&"chicken")
	sample.actual[&"beef"] = 100.0
	result = Model.evaluate(sample)
	_expect(result.score == 80 and result.penalties.quantity == 0.0, "Подмена мяса должна давать 80 без штрафа количества")
	_expect(result.reasons.size() == 1 and result.reasons[0].category == &"composition" and result.reasons[0].penalty == 20.0, "Нет причины подмены")
	sample.guest = Model.Guest.NEIGHBOUR
	_expect(Model.evaluate(sample).score == 70, "Соседка должна получить 70 за подмену")
	sample.actual.clear()
	sample.actual[&"beef"] = 100.0
	sample.actual[&"fries"] = 40.0
	result = Model.evaluate(sample)
	_expect(result.penalties.composition == 60.0 and result.score == 40, "Множитель соседки должен применяться после предела 40")
	_expect(result.penalties.quantity == 0.0 and result.penalties.sauce == 0.0, "Отсутствующие продукты оштрафованы дважды")
	sample = _sample()
	sample.actual[&"chicken"] = 0.0
	_expect(Model.evaluate(sample).score == 90, "Ноль фактического мяса должен быть отсутствием, не количеством")
	sample = _sample()
	sample.actual.erase(&"basic_sauce")
	sample.actual[&"garlic_sauce"] = 20.0
	sample.sauce_uniformity = 0.0
	result = Model.evaluate(sample)
	_expect(result.score == 90 and result.penalties.sauce == 0.0, "Замена соуса должна дать одно несовпадение без второго штрафа покрытия")
	sample = _sample()
	sample.actual[&"beef"] = 100.0
	_expect(Model.evaluate(sample).score == 90, "Лишний продукт не должен считаться заменой")
	sample.actual[&"beef"] = 0.0
	_expect(Model.evaluate(sample).score == 100, "Нулевой лишний продукт не должен давать штраф")


func _test_quantity() -> void:
	var sample: Model.Sample = _sample()
	for amount: float in [90.0, 100.0, 110.0]:
		sample.actual[&"chicken"] = amount
		var result: Model.Result = Model.evaluate(sample)
		_expect(result.score == 100 and result.reasons.is_empty(), "Допуск ±10%% нарушен на %s" % amount)
	for amount: float in [70.0, 130.0]:
		sample.actual[&"chicken"] = amount
		_near(Model.evaluate(sample).penalties.quantity, 5.0, "Линейный штраф на 30% ошибки")
	for amount: float in [50.0, 150.0, 10000.0, 0.01]:
		sample.actual[&"chicken"] = amount
		_near(Model.evaluate(sample).penalties.quantity, 10.0, "Предел одного ингредиента")
	for id: StringName in sample.actual:
		sample.actual[id] = sample.expected[id] * 2.0
	_expect(Model.evaluate(sample).penalties.quantity == 30.0, "Нарушен общий предел количества")
	sample.actual.erase(&"basic_sauce")
	_near(Model.evaluate(sample).penalties.sauce, 0.0, "Отсутствующий соус не должен штрафоваться за покрытие")


func _test_categories() -> void:
	var sample: Model.Sample = _sample()
	sample.untidy_fold = true
	_expect(Model.evaluate(sample).score == 90, "Сгиб должен давать -10")
	sample.untidy_fold = false
	_expect(Model.evaluate(sample).score == 100, "Исправленный сгиб оставил штраф")
	for count: int in [0, 1, 2, 3, 4, 100]:
		sample.falls = count
		_near(Model.evaluate(sample).penalties.falls, minf(count * 5.0, 15.0), "Падения/предел")
	sample = _sample()
	for uniformity: float in [0.0, 0.5, 1.0]:
		sample.sauce_uniformity = uniformity
		_near(Model.evaluate(sample).penalties.sauce, 10.0 * (1.0 - uniformity), "Покрытие соуса независимо от количества")
	for ratio: float in [0.0, 0.5, 1.0]:
		_near(Model.heat_penalty(ratio, 0.0), 30.0 * (1.0 - ratio), "Недожаренность")
	for seconds: float in [0.0, 7.5, 15.0, 100.0]:
		_near(Model.heat_penalty(1.0, seconds), minf(20.0 * seconds / 15.0, 20.0), "Лишняя поджарка")
	for pair: Vector2 in [Vector2(0, 0), Vector2(20, 0), Vector2(40, 10), Vector2(60, 20), Vector2(1000, 20)]:
		_near(Model.cooling_penalty(pair.x), pair.y, "Остывание/предел")
	for pair: Vector2 in [Vector2(0, 0), Vector2(30, 0), Vector2(75, 15), Vector2(120, 30), Vector2(1000, 30)]:
		_near(Model.waiting_penalty(pair.x, 120.0), pair.y, "Ожидание/предел")
	_near(Model.waiting_penalty(60.0, 90.0), 15.0, "Терпение курьера")


func _test_order_of_operations() -> void:
	var sample: Model.Sample = _sample()
	sample.guest = Model.Guest.CRISPY_LOVER
	sample.heat_ratio = 0.0
	sample.seconds_since_removed = 60.0
	var result: Model.Result = Model.evaluate(sample)
	_expect(result.penalties.heat == 45.0 and result.penalties.cooling == 30.0 and result.score == 25, "Множители любителя/пределы изменены")
	sample = _sample()
	sample.waited_seconds = 119.99
	_expect(Model.evaluate(sample).score == 70, "Предел терпения применён раньше границы")
	sample.waited_seconds = 120.0
	result = Model.evaluate(sample)
	_expect(result.score == 30 and not result.success and result.reasons[-1].category == &"patience", "На границе терпения оценка не ограничена 30")
	sample.patience_seconds = 90.0
	sample.waited_seconds = 90.0
	_expect(Model.evaluate(sample).score == 30, "Курьер не ограничен на 90 секундах")
	sample.heat_ratio = 0.0
	sample.seconds_since_removed = 60.0
	sample.untidy_fold = true
	sample.falls = 5
	sample.sauce_uniformity = 0.0
	_expect(Model.evaluate(sample).score == 0, "Отрицательная оценка/неверный порядок ограничения")
	sample = _sample()
	sample.sauce_uniformity = 0.974
	sample.seconds_since_removed = 20.52
	result = Model.evaluate(sample)
	_expect(result.score == 99, "Нельзя округлять каждую категорию отдельно")
	sample.sauce_uniformity = 0.94 # -0.6
	result = Model.evaluate(sample)
	_expect(result.score == 99, "Округление только итоговой оценки")
	sample = _sample()
	sample.seconds_after_ready = 14.999
	_expect(Model.evaluate(sample).can_serve, "Выдача запрещена до подгорания")
	sample.seconds_after_ready = 15.0
	result = Model.evaluate(sample)
	_expect(not result.can_serve and not result.success and result.reasons[-1].category == &"burnt", "Подгоревшее блюдо разрешено выдать")


func _test_invalid_and_isolation() -> void:
	var sample: Model.Sample = _sample()
	var expected: Dictionary = sample.expected.duplicate(true)
	var actual: Dictionary = sample.actual.duplicate(true)
	var first: Model.Result = Model.evaluate(sample)
	first.penalties[&"quantity"] = 999.0
	first.reasons.append({"text": "подмена"})
	_expect(Model.evaluate(sample).score == 100 and sample.expected == expected and sample.actual == actual, "Оценка меняет входы/следующий результат")
	for field: String in ["sauce_uniformity", "heat_ratio", "seconds_after_ready", "seconds_since_removed", "waited_seconds", "patience_seconds"]:
		for invalid: float in [-1.0, NAN, INF]:
			sample = _sample()
			sample.set(field, invalid)
			var result: Model.Result = Model.evaluate(sample)
			_expect(not result.is_valid() and result.score == -1 and not result.errors.is_empty(), "Принят некорректный %s" % field)
	for amount: float in [-1.0, NAN, INF]:
		sample = _sample()
		sample.actual[&"chicken"] = amount
		_expect(not Model.evaluate(sample).is_valid(), "Принято некорректное количество")
	sample = _sample()
	sample.categories.erase(&"chicken")
	_expect(not Model.evaluate(sample).is_valid(), "Нет категории продукта")
	sample = _sample()
	sample.expected[&"chicken"] = 0.0
	_expect(not Model.evaluate(sample).is_valid(), "Разрешено деление на нулевую норму")
	sample = _sample()
	sample.patience_seconds = 30.0
	_expect(not Model.evaluate(sample).is_valid(), "Разрешено нулевое окно ожидания")
	sample = _sample()
	sample.heat_ratio = 0.5
	sample.seconds_after_ready = 1.0
	_expect(not Model.evaluate(sample).is_valid(), "Противоречивые данные готовности приняты")
	_expect(not Model.evaluate(null).is_valid(), "Принят отсутствующий образец")
	_expect(not Model.evaluate(_sample(), null).is_valid(), "Приняты отсутствующие правила")
	sample = _sample()
	sample.falls = -1
	_expect(not Model.evaluate(sample).is_valid(), "Приняты отрицательные падения")
	sample = _sample()
	sample.sauce_uniformity = 1.01
	_expect(not Model.evaluate(sample).is_valid(), "Принято покрытие свыше 100%")
	sample = _sample()
	sample.expected[&"chicken"] = NAN
	_expect(not Model.evaluate(sample).is_valid(), "Принята неконечная норма")
	var rules := ResourceLoader.load("res://data/balance/satisfaction_rules.tres", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as SatisfactionRules
	rules.quantity_saturation.value = rules.quantity_tolerance.value
	_expect(not Model.evaluate(_sample(), rules).is_valid(), "Принято нулевое окно штрафа количества")


func _near(actual: float, expected: float, message: String) -> void:
	_expect(absf(actual - expected) < 1e-8, "%s: %s вместо %s" % [message, actual, expected])


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
