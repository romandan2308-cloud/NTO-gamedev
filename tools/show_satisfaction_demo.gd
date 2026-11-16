extends SceneTree

const Model = preload("res://game/orders/satisfaction_model.gd")
var _failed: bool = false


func _initialize() -> void:
	print("T10: модельные входы; линейные формулы и порядок множителей provisional.")
	print("Метаданные параметров: res://data/balance/satisfaction_rules.tres")
	var sample := Model.Sample.new()
	sample.expected = {&"chicken": 100.0, &"plain_lavash": 1.0, &"basic_sauce": 20.0}
	sample.actual = sample.expected.duplicate()
	sample.categories = {&"chicken": &"meat", &"beef": &"meat", &"plain_lavash": &"lavash", &"basic_sauce": &"sauce"}
	_show("Идеальное блюдо", sample, 100)
	sample.actual.erase(&"chicken")
	sample.actual[&"beef"] = 100.0
	_show("Подмена мяса", sample, 80)
	sample.guest = Model.Guest.NEIGHBOUR
	_show("Та же подмена соседке", sample, 70)
	sample.guest = Model.Guest.NORMAL
	sample.actual = sample.expected.duplicate()
	sample.waited_seconds = 120.0
	_show("Правильное блюдо при исчерпании терпения", sample, 30)
	sample.waited_seconds = 0.0
	sample.actual[&"chicken"] = 130.0
	_show("Курицы на 30% больше нормы", sample, 95)
	sample.actual = sample.expected.duplicate()
	sample.guest = Model.Guest.CRISPY_LOVER
	sample.heat_ratio = 0.5
	sample.seconds_since_removed = 40.0
	_show("Любитель хрустящего: недожарено и остыло", sample, 63)
	if not _failed:
		print("VALID: контрольные примеры довольства проверены")
	quit(1 if _failed else 0)


func _show(title: String, sample: Model.Sample, expected_score: int) -> void:
	var result: Model.Result = Model.evaluate(sample)
	print("\n%s" % title)
	print("Вход: %s" % JSON.stringify({"expected": sample.expected, "actual": sample.actual,
		"guest": Model.Guest.keys()[sample.guest], "heat_ratio": sample.heat_ratio,
		"seconds_since_removed": sample.seconds_since_removed, "waited_seconds": sample.waited_seconds,
		"patience_seconds": sample.patience_seconds}))
	print("Оценка: %d; штрафы: %s; причины: %s" % [result.score, JSON.stringify(result.penalties), JSON.stringify(result.reasons)])
	if not result.is_valid() or result.score != expected_score:
		_failed = true
		push_error("Пример %s: ожидалась оценка %d, получена %d; %s" % [title, expected_score, result.score, result.errors])
