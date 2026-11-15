extends SceneTree

var _catalog: GameDataCatalog
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	_expect(loaded.is_valid(), "Каталог не загрузился: %s" % "; ".join(loaded.errors))
	if not loaded.is_valid():
		quit(1)
		return
	_catalog = loaded.catalog
	_test_design_table()
	_test_sizes_and_balance()
	_test_invalid_amounts()
	_test_ids_and_references()
	_test_stock_and_metadata()
	_test_checked_loading()
	_expect(_catalog.validation_errors().is_empty(), "Негативные проверки изменили исходный каталог")
	_expect(is_equal_approx(_catalog.find_ingredient(&"chicken").base_amount.value, 100.0), "Клонирование тестов изменило оригинальную норму")
	if _failures == 0:
		print("PASS: данные продуктов и баланс (%d проверок)" % _checks)
	else:
		print("FAIL: данные продуктов и баланс — %d ошибок из %d проверок" % [_failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_design_table() -> void:
	# Независимые ожидаемые значения: таблица раздела 14 описания игры v0.2.
	var expected: Array = [
		[&"chicken", 100.0, 35.0, 90.0, 7.0],
		[&"beef", 100.0, 50.0, 110.0, 5.0],
		[&"mystery_filling", 100.0, 15.0, 55.0, -1.0],
		[&"cucumber", 30.0, 5.0, 15.0, 8.0],
		[&"pickled_cucumber", 30.0, 5.0, 15.0, 8.0],
		[&"carrot", 30.0, 4.0, 12.0, 8.0],
		[&"fries", 40.0, 7.0, 20.0, 8.0],
		[&"basic_sauce", 20.0, 3.0, 10.0, 7.0],
		[&"cheese_sauce", 20.0, 6.0, 15.0, 6.0],
		[&"garlic_sauce", 20.0, 4.0, 12.0, 7.0],
		[&"plain_lavash", 1.0, 8.0, 25.0, -1.0],
		[&"cheese_lavash", 1.0, 14.0, 40.0, 8.0],
	]
	_expect(_catalog.ingredients.size() == expected.size(), "Ассортимент должен содержать все 12 продуктов")
	for row: Array in expected:
		var ingredient: IngredientDefinition = _catalog.find_ingredient(row[0])
		_expect(ingredient != null, "Отсутствует продукт %s" % row[0])
		if ingredient == null:
			continue
		_expect(is_equal_approx(ingredient.base_amount.value, row[1]), "%s: неверная норма" % row[0])
		_expect(is_equal_approx(ingredient.cost_per_portion.value, row[2]), "%s: неверная стоимость" % row[0])
		_expect(is_equal_approx(ingredient.price_addition.value, row[3]), "%s: неверная добавка к цене" % row[0])
		_expect(ingredient.definition_status == "approved", "%s: ассортимент утверждён" % row[0])
		for parameter: DesignValue in [ingredient.base_amount, ingredient.cost_per_portion, ingredient.price_addition]:
			_expect(parameter.status == "provisional", "%s: число баланса ещё не утверждено" % row[0])
		if row[4] < 0.0:
			_expect(ingredient.unlimited and ingredient.initial_stock == null, "%s: должен быть бесконечный источник" % row[0])
		else:
			_expect(not ingredient.unlimited and ingredient.initial_stock != null, "%s: требуется конечный запас" % row[0])
			if ingredient.initial_stock != null:
				_expect(is_equal_approx(ingredient.initial_stock.value, row[4]), "%s: неверный стартовый запас" % row[0])
				_expect(ingredient.initial_stock.status == "provisional", "%s: запас ещё не утверждён" % row[0])


func _test_sizes_and_balance() -> void:
	_expect(_catalog.sizes.size() == 3, "Должно быть три размера")
	for row: Array in [[&"small", 0.75], [&"medium", 1.0], [&"large", 1.25]]:
		var size: PortionSizeDefinition = _catalog.find_size(row[0])
		_expect(size != null, "Отсутствует размер %s" % row[0])
		if size != null:
			_expect(is_equal_approx(size.multiplier.value, row[1]), "Неверный коэффициент %s" % row[0])
			_expect(size.definition_status == "approved" and size.multiplier.status == "provisional", "Статус размера и его коэффициента смешан")
	_expect(_catalog.balance.base_size_id == &"medium", "Базовая норма относится к средней шаурме")
	_expect(is_equal_approx(_catalog.balance.base_work_price.value, 40.0), "Неверная базовая цена работы")
	_expect(is_equal_approx(_catalog.balance.ingredient_application_seconds.value, 3.0), "Неверное предложенное время нанесения")
	_expect(is_equal_approx(_catalog.balance.sauce_application_seconds.value, 2.0), "Неверное предложенное время соуса")
	_expect(is_equal_approx(_catalog.balance.recovered_meat_amount.value, 100.0), "Неверная предложенная восстановленная порция")
	_expect(_catalog.find_ingredient(&"missing") == null, "Поиск неизвестного продукта должен вернуть null")
	_expect(_catalog.find_size(&"missing") == null, "Поиск неизвестного размера должен вернуть null")


func _test_invalid_amounts() -> void:
	for value: float in [-1.0, 0.0, NAN, INF]:
		var bad: GameDataCatalog = _clone()
		bad.ingredients[0].base_amount.value = value
		_expect(_has_error(bad, ".base_amount"), "Недопустимая норма не отклонена: %s" % value)
	for field: String in ["cost_per_portion", "price_addition", "initial_stock"]:
		var bad: GameDataCatalog = _clone()
		var parameter: DesignValue = bad.ingredients[0].get(field)
		parameter.value = -1.0
		_expect(_has_error(bad, "." + field), "Отрицательное поле не отклонено: %s" % field)
	var bad_size: GameDataCatalog = _clone()
	bad_size.sizes[0].multiplier.value = 0.0
	_expect(_has_error(bad_size, ".multiplier"), "Нулевой коэффициент размера не отклонён")
	var zero_stock: GameDataCatalog = _clone()
	zero_stock.ingredients[0].initial_stock.value = 0.0
	_expect(zero_stock.validation_errors().is_empty(), "Нулевой конечный запас должен быть допустим")


func _test_ids_and_references() -> void:
	var bad: GameDataCatalog = _clone()
	bad.ingredients[0].id = &""
	_expect(_has_error(bad, "ID"), "Пустой ID продукта не отклонён")
	bad = _clone()
	bad.ingredients.append(bad.ingredients[0])
	_expect(_has_error(bad, "повторяющийся ID"), "Повторный ID продукта не отклонён")
	bad = _clone()
	bad.sizes.append(bad.sizes[0])
	_expect(_has_error(bad, "повторяющийся ID"), "Повторный ID размера не отклонён")
	bad = _clone()
	bad.balance.base_size_id = &"missing"
	_expect(_has_error(bad, "неизвестный ID"), "Неизвестный ID базового размера не отклонён")
	bad = _clone()
	bad.ingredients[0] = null
	_expect(_has_error(bad, "отсутствует ресурс продукта"), "Отсутствующий ресурс не отклонён")
	bad = _clone()
	bad.ingredients.clear()
	bad.sizes.clear()
	bad.balance = null
	_expect(bad.validation_errors().size() >= 3, "Пустые обязательные разделы не отклонены")


func _test_stock_and_metadata() -> void:
	var bad: GameDataCatalog = _clone()
	bad.ingredients[0].initial_stock = null
	_expect(_has_error(bad, ".initial_stock"), "Конечный источник без запаса не отклонён")
	bad = _clone()
	bad.ingredients[0].unlimited = true
	_expect(_has_error(bad, ".initial_stock"), "Бесконечный источник с числовым запасом не отклонён")
	bad = _clone()
	bad.ingredients[0].category = "unknown"
	_expect(_has_error(bad, "категория"), "Неизвестная категория не отклонена")
	bad = _clone()
	bad.ingredients[0].base_amount.status = "unconfirmed"
	_expect(_has_error(bad, "статус"), "Неизвестный статус не отклонён")
	bad = _clone()
	bad.ingredients[0].base_amount.source = " "
	_expect(_has_error(bad, "источник"), "Пустой источник не отклонён")
	bad = _clone()
	bad.ingredients[0].base_amount.unit = &"seconds"
	_expect(_has_error(bad, "единица"), "Неверная единица не отклонена")


func _test_checked_loading() -> void:
	var missing: GameDataCatalog.LoadResult = GameDataCatalog.load_checked("res://data/no_such_catalog.tres")
	_expect(not missing.is_valid() and missing.catalog == null and not missing.errors.is_empty(), "Отсутствующий файл не отклонён загрузчиком")
	var path: String = "user://t03_invalid_%d.tres" % Time.get_ticks_usec()
	var bad: GameDataCatalog = _clone()
	# В сохранённой пробе дефект должен быть встроен в файл, а не остаться
	# ссылкой на корректный внешний chicken.tres.
	bad.ingredients[0] = bad.ingredients[0].duplicate(true) as IngredientDefinition
	bad.ingredients[0].base_amount = bad.ingredients[0].base_amount.duplicate(true) as DesignValue
	bad.ingredients[0].base_amount.value = -1.0
	var saved: Error = ResourceSaver.save(bad, path)
	_expect(saved == OK, "Не удалось сохранить временный каталог для проверки загрузки")
	if saved == OK:
		var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked(path)
		_expect(not loaded.is_valid() and loaded.catalog == null and not loaded.errors.is_empty(), "Загрузчик пропустил отрицательную норму в .tres")
		_expect("; ".join(loaded.errors).contains(".base_amount"), "Загрузчик должен сообщить о неверной норме, а не постороннем дефекте")
		_expect(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "Временный каталог не удалён")


func _clone() -> GameDataCatalog:
	# duplicate(true) сохраняет общие внешние ресурсы; негативным пробам нужен
	# отдельный граф данных, включая ссылки внутри типизированных массивов.
	return ResourceLoader.load(GameDataCatalog.DEFAULT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GameDataCatalog


func _has_error(catalog: GameDataCatalog, fragment: String) -> bool:
	for error: String in catalog.validation_errors():
		if error.contains(fragment):
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
