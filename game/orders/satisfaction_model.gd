class_name SatisfactionModel
extends RefCounted

const DEFAULT_RULES: SatisfactionRules = preload("res://data/balance/satisfaction_rules.tres")
enum Guest { NORMAL, NEIGHBOUR, CRISPY_LOVER }


class Sample extends RefCounted:
	# Количество фактически присутствующего продукта, а не выбранный инструмент.
	var expected: Dictionary[StringName, float] = {}
	var actual: Dictionary[StringName, float] = {}
	var categories: Dictionary[StringName, StringName] = {}
	var guest: Guest = Guest.NORMAL
	var untidy_fold: bool = false
	var falls: int = 0
	# Доля центральной зоны с равномерным соусом: модельный вход T10.
	var sauce_uniformity: float = 1.0
	var heat_ratio: float = 1.0
	var seconds_after_ready: float = 0.0
	var seconds_since_removed: float = 0.0
	var waited_seconds: float = 0.0
	var patience_seconds: float = 120.0


class Result extends RefCounted:
	var errors := PackedStringArray()
	var score: int = -1
	var raw_score: float = 0.0
	var success: bool = false
	var can_serve: bool = false
	var penalties: Dictionary[StringName, float] = {}
	var reasons: Array[Dictionary] = []


	func is_valid() -> bool:
		return errors.is_empty() and score >= 0


# Все формулы ниже provisional, кроме явно заданных дизайном пределов.
# Отрицательные/неконечные входы отклоняются до вычисления оценок.
static func evaluate(sample: Sample, rules: SatisfactionRules = DEFAULT_RULES) -> Result:
	var result := Result.new()
	result.errors = validation_errors(sample, rules)
	if not result.errors.is_empty():
		return result
	var composition_multiplier: float = rules.neighbour_multiplier.value if sample.guest == Guest.NEIGHBOUR else 1.0
	var heat_multiplier: float = rules.crispy_multiplier.value if sample.guest == Guest.CRISPY_LOVER else 1.0
	_add(result, &"composition", "Неверный состав", composition_penalty(sample, rules), composition_multiplier)
	if result.penalties[&"composition"] > 0.0:
		result.reasons[-1]["details"] = _ingredient_details(sample, false, rules)
	_add(result, &"quantity", "Количество продуктов", quantity_penalty(sample, rules))
	if result.penalties[&"quantity"] > 0.0:
		result.reasons[-1]["details"] = _ingredient_details(sample, true, rules)
	_add(result, &"folding", "Неаккуратное сворачивание", rules.folding.value if sample.untidy_fold else 0.0)
	_add(result, &"falls", "Падения блюда", minf(sample.falls * rules.fall.value, rules.fall_cap.value))
	# При отсутствии/замене заказанного соуса — только состав, без второго штрафа.
	var matching_sauce: bool = false
	for id: StringName in sample.expected:
		if sample.categories[id] == &"sauce" and sample.actual.get(id, 0.0) > 0.0:
			matching_sauce = true
	_add(result, &"sauce", "Неравномерное покрытие соусом", sauce_penalty(sample.sauce_uniformity, rules) if matching_sauce else 0.0)
	_add(result, &"heat", "Недожаренность" if sample.heat_ratio < 1.0 else "Лишняя поджарка", heat_penalty(sample.heat_ratio, sample.seconds_after_ready, rules), heat_multiplier)
	_add(result, &"cooling", "Остывание", cooling_penalty(sample.seconds_since_removed, rules), heat_multiplier)
	_add(result, &"waiting", "Ожидание", waiting_penalty(sample.waited_seconds, sample.patience_seconds, rules))
	var total: float = 0.0
	for penalty: float in result.penalties.values():
		total += penalty
	result.raw_score = rules.initial_score.value - total
	var score: float = clampf(result.raw_score, 0.0, rules.initial_score.value)
	if sample.waited_seconds >= sample.patience_seconds:
		result.reasons.append({"category": &"patience", "text": "Терпение исчерпано: оценка не выше %s" % str(rules.patience_score_cap.value), "penalty": maxf(0.0, score - rules.patience_score_cap.value), "provisional": true})
		score = minf(score, rules.patience_score_cap.value)
	result.score = roundi(score)
	# Диагностическая оценка подгоревшего блюда не разрешает его выдать.
	result.can_serve = sample.seconds_after_ready < rules.burn_window.value
	if not result.can_serve:
		result.reasons.append({"category": &"burnt", "text": "Блюдо подгорело: выдача запрещена", "penalty": 0.0, "provisional": false})
	result.success = result.can_serve and result.score >= rules.success_threshold.value
	return result


static func composition_penalty(sample: Sample, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	var penalty: float = 0.0
	for category: StringName in [&"meat", &"lavash", &"sauce", &"addon"]:
		var missing: int = 0
		var extra: int = 0
		for id: StringName in sample.expected:
			if sample.categories[id] == category and sample.actual.get(id, 0.0) == 0.0:
				missing += 1
		for id: StringName in sample.actual:
			if sample.categories[id] == category and sample.actual[id] > 0.0 and not sample.expected.has(id):
				extra += 1
		# Для одиночных категорий замена — одно несовпадение; добавки
		# считаются отдельно как отсутствующие/лишние (provisional).
		var replacements: int = mini(missing, extra) if category != &"addon" else 0
		penalty += replacements * (rules.meat_replacement.value if category == &"meat" else rules.composition_mismatch.value)
		penalty += (missing + extra - 2 * replacements) * rules.composition_mismatch.value
	return minf(penalty, rules.composition_cap.value)


static func quantity_penalty(sample: Sample, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	var penalty: float = 0.0
	for id: StringName in sample.expected:
		penalty += _quantity_item(sample.expected[id], sample.actual.get(id, 0.0), rules)
	return minf(penalty, rules.quantity_cap.value)


static func sauce_penalty(uniformity: float, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	return rules.sauce_cap.value * clampf(1.0 - uniformity, 0.0, 1.0)


static func heat_penalty(ratio: float, seconds_after_ready: float, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	if ratio < 1.0:
		return rules.undercooked_cap.value * clampf(1.0 - ratio, 0.0, 1.0)
	return rules.overcooked_cap.value * clampf(seconds_after_ready / rules.burn_window.value, 0.0, 1.0)


static func cooling_penalty(seconds: float, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	return rules.cooling_cap.value * clampf((seconds - rules.cooling_grace.value) / rules.cooling_window.value, 0.0, 1.0)


static func waiting_penalty(seconds: float, patience: float, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	return rules.waiting_cap.value * waiting_fraction(seconds, patience, rules)


static func waiting_fraction(seconds: float, patience: float, rules: SatisfactionRules = DEFAULT_RULES) -> float:
	return clampf((seconds - rules.waiting_grace.value) / (patience - rules.waiting_grace.value), 0.0, 1.0)


static func validation_errors(sample: Sample, rules: SatisfactionRules) -> PackedStringArray:
	var errors := PackedStringArray()
	if sample == null or rules == null:
		errors.append("Нужны входные данные блюда и правила оценки")
		return errors
	errors.append_array(rules.validation_errors())
	if not errors.is_empty():
		return errors
	for values: Dictionary in [sample.expected, sample.actual]:
		for id: StringName in values:
			if id.is_empty() or not sample.categories.has(id) or sample.categories[id] not in [&"meat", &"lavash", &"sauce", &"addon"]:
				errors.append("Неизвестная категория продукта: %s" % id)
			if not is_finite(values[id]) or values[id] < 0.0:
				errors.append("Некорректное количество: %s" % id)
	for amount: float in sample.expected.values():
		if amount <= 0.0:
			errors.append("Ожидаемая норма должна быть положительной")
	if sample.expected.is_empty():
		errors.append("Нет состава заказа")
	if sample.guest not in Guest.values() or sample.falls < 0:
		errors.append("Некорректный гость или число падений")
	for value: float in [sample.sauce_uniformity, sample.heat_ratio, sample.seconds_after_ready, sample.seconds_since_removed, sample.waited_seconds, sample.patience_seconds]:
		if not is_finite(value) or value < 0.0:
			errors.append("Времена и показатели должны быть конечными и неотрицательными")
	if sample.sauce_uniformity > 1.0 or sample.patience_seconds <= rules.waiting_grace.value:
		errors.append("Некорректная равномерность или предел терпения")
	if sample.heat_ratio < 1.0 and sample.seconds_after_ready > 0.0:
		errors.append("Недоготовленное блюдо не может иметь время после готовности")
	return errors


static func _add(result: Result, id: StringName, text: String, base: float, multiplier: float = 1.0) -> void:
	var penalty: float = base * multiplier
	if is_zero_approx(penalty):
		penalty = 0.0
	result.penalties[id] = penalty
	if penalty > 0.0:
		result.reasons.append({"category": id, "text": text, "base_penalty": base, "multiplier": multiplier, "penalty": penalty, "provisional": true})


static func _ingredient_details(sample: Sample, quantity: bool, rules: SatisfactionRules) -> Array[Dictionary]:
	var details: Array[Dictionary] = []
	var ids: Array = sample.expected.keys()
	for id: StringName in sample.actual:
		if id not in ids:
			ids.append(id)
	for id: StringName in ids:
		var expected: float = sample.expected.get(id, 0.0)
		var actual: float = sample.actual.get(id, 0.0)
		if quantity:
			var penalty: float = _quantity_item(expected, actual, rules)
			if penalty > 0.0:
				details.append({"ingredient_id": id, "expected_amount": expected, "actual_amount": actual, "uncapped_penalty": penalty})
		elif (expected > 0.0) != (actual > 0.0):
			details.append({"ingredient_id": id, "expected_amount": expected, "actual_amount": actual})
	return details


static func _quantity_item(expected: float, actual: float, rules: SatisfactionRules) -> float:
	if expected <= 0.0 or actual <= 0.0:
		return 0.0
	var relative_error: float = absf(actual / expected - 1.0)
	# Только погрешность double на точной границе, не игровой допуск.
	if relative_error <= rules.quantity_tolerance.value + 1e-12:
		return 0.0
	return rules.quantity_per_ingredient.value * clampf((relative_error - rules.quantity_tolerance.value) / (rules.quantity_saturation.value - rules.quantity_tolerance.value), 0.0, 1.0)
