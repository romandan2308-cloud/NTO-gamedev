extends SceneTree

class Fixture extends RefCounted:
	var economy := EconomyService.new()
	var inventory: InventoryService


	func _init(catalog: GameDataCatalog) -> void:
		inventory = InventoryService.create(catalog, economy).inventory


var _checks: int = 0
var _failures: int = 0
var _catalog: GameDataCatalog


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(15.0).timeout.connect(func() -> void:
		push_error("Проверка запасов не завершилась за 15 секунд")
		await AudioTestCleanup.finish(self,1))
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	_expect(loaded.is_valid(), "Каталог для запасов не загружен")
	if not loaded.is_valid():
		await AudioTestCleanup.finish(self,1)
		return
	_catalog = loaded.catalog
	_test_finite_stocks()
	_test_unlimited_and_income()
	_test_recovered_priority()
	_test_invalid_and_conflicting_commands()
	_test_precision_and_snapshots()
	_test_setup_validation()
	await _test_lifecycle()
	if _failures == 0:
		print("PASS: остатки и финансовый журнал (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _test_finite_stocks() -> void:
	# Независимые контрольные величины из таблицы v0.2: остаток в единицах/листах, полная стоимость.
	var expected: Dictionary = {
		&"chicken": [700.0, 245.0], &"beef": [500.0, 250.0],
		&"cucumber": [240.0, 40.0], &"pickled_cucumber": [240.0, 40.0],
		&"carrot": [240.0, 32.0], &"fries": [320.0, 56.0],
		&"basic_sauce": [140.0, 21.0], &"cheese_sauce": [120.0, 36.0],
		&"garlic_sauce": [140.0, 28.0], &"cheese_lavash": [8.0, 112.0],
	}
	for id: StringName in expected:
		var f := Fixture.new(_catalog)
		_expect(f.inventory.stocks().size() == 12, "Не все продукты получили состояние")
		_expect(f.inventory.stock(id)["remaining"] == expected[id][0], "Неверный начальный остаток %s" % id)
		var used: EconomyService.Result = f.inventory.consume(&"empty", id, 10000.0)
		_expect(used.status == EconomyService.Status.APPLIED and used.entry["amount"] == expected[id][0], "Сверхзапрос не ограничен фактическим остатком %s" % id)
		_expect(f.inventory.stock(id)["remaining"] == 0.0, "Остаток не ограничен нулём %s" % id)
		_near(f.economy.expenses, expected[id][1], "Списана стоимость запрошенного, а не выданного количества %s" % id)
		_expect(not f.inventory.consume(&"extra", id, 1.0).is_ok() and f.economy.entries().size() == 1, "Нулевой запас дал продукт или повторный расход %s" % id)
		_expect(f.inventory.consume(&"empty", id, 10000.0).status == EconomyService.Status.REPLAYED and f.economy.entries().size() == 1, "Повтор после исчерпания не вернул исходную операцию %s" % id)
	var partial := Fixture.new(_catalog)
	partial.inventory.consume(&"first", &"chicken", 699.75)
	var last: EconomyService.Result = partial.inventory.consume(&"last", &"chicken", 1.0)
	_expect(last.entry["amount"] == 0.25 and partial.inventory.stock(&"chicken")["remaining"] == 0.0, "Последний дробный остаток потерян")
	_near(partial.economy.expenses, 245.0, "Частичное исчерпание изменило полную стоимость")


func _test_unlimited_and_income() -> void:
	var f := Fixture.new(_catalog)
	for id: StringName in [&"plain_lavash", &"mystery_filling"]:
		_expect(f.inventory.stock(id)["unlimited"] and not f.inventory.stock(id).has("remaining"), "Бесконечность задана числовым остатком")
	f.inventory.consume(&"sheet", &"plain_lavash", 1.0)
	f.inventory.consume(&"paid", &"mystery_filling", 100.0)
	_expect(f.economy.expenses == 23.0 and f.economy.profit == -23.0, "Бесконечный источник бесплатен или отрицательная прибыль запрещена")
	_expect(f.economy.record_revenue(&"order:1", 192.0).status == EconomyService.Status.APPLIED, "Модельная выручка отклонена")
	_expect(f.economy.record_revenue(&"order:1", 192.0).status == EconomyService.Status.REPLAYED, "Повторная выручка не распознана")
	_expect(f.economy.revenue == 192.0 and f.economy.profit == 169.0 and f.economy.entries().size() == 3, "Повторная оплата увеличила выручку")
	_expect(not f.economy.record_revenue(&"order:1", 193.0).is_ok() and f.economy.revenue == 192.0, "Повтор ID изменил цену")
	_expect(f.economy.record_revenue(&"order:free", 0.0).is_ok() and f.economy.revenue == 192.0, "Нулевая допустимая цена повредила журнал")
	f.inventory.consume(&"more", &"plain_lavash", 100.0)
	_expect(f.economy.expenses == 823.0 and f.inventory.stock(&"plain_lavash")["unlimited"], "Платный бесконечный источник исчерпан или не оплачен")


func _test_recovered_priority() -> void:
	var f := Fixture.new(_catalog)
	f.inventory.consume(&"spill", &"chicken", 20.0)
	_expect(f.inventory.restore_recovered(&"pile:1", 100.0).status == EconomyService.Status.APPLIED, "Резерв не восстановлен")
	_expect(f.inventory.recovered_amount == 100.0 and f.economy.expenses == 7.0, "Восстановление вернуло или повторно списало стоимость")
	var free: EconomyService.Result = f.inventory.consume(&"free", &"mystery_filling", 40.0)
	_expect(free.entry["recovered_amount"] == 40.0 and free.entry["paid_amount"] == 0.0 and free.entry["expense"] == 0.0, "Резерв не использован первым")
	var mixed: EconomyService.Result = f.inventory.consume(&"mixed", &"mystery_filling", 100.0)
	_expect(mixed.entry["recovered_amount"] == 60.0 and mixed.entry["paid_amount"] == 40.0 and mixed.entry["expense"] == 6.0, "Смешанный расход неверно разделён")
	_expect(f.inventory.recovered_amount == 0.0 and f.economy.expenses == 13.0, "Смешанный расход изменил исходный расход или ушёл ниже нуля")
	f.inventory.restore_recovered(&"pile:1", 100.0)
	_expect(f.inventory.recovered_amount == 0.0, "Повтор восстановления после расхода повторно пополнил резерв")
	f.inventory.consume(&"mixed", &"mystery_filling", 100.0)
	_expect(f.economy.expenses == 13.0, "Повтор смешанного расхода повторно списал деньги")
	f.inventory.consume(&"paid-after", &"mystery_filling", 20.0)
	_expect(f.economy.expenses == 16.0, "Платный источник недоступен после исчерпания резерва")
	f.inventory.restore_recovered(&"pile:2", 50.0)
	f.inventory.consume(&"other", &"beef", 10.0)
	_expect(f.inventory.recovered_amount == 50.0, "Резерв использован вместо другого выбранного продукта")
	var exact: EconomyService.Result = f.inventory.consume(&"exact", &"mystery_filling", 50.0)
	_expect(exact.entry["paid_amount"] == 0.0 and f.inventory.recovered_amount == 0.0, "На границе резерва начислена лишняя стоимость")


func _test_invalid_and_conflicting_commands() -> void:
	var f := Fixture.new(_catalog)
	for bad: float in [0.0, -1.0, NAN, INF, -INF]:
		_expect(not f.inventory.consume(&"bad", &"chicken", bad).is_ok(), "Принят недопустимый расход")
		_expect(not f.inventory.restore_recovered(&"bad", bad).is_ok(), "Принят недопустимый резерв")
	for bad: float in [-1.0, NAN, INF, -INF]:
		_expect(not f.economy.record_revenue(&"bad", bad).is_ok(), "Принята недопустимая выручка")
	_expect(not f.inventory.consume(&"bad", &"unknown", 1.0).is_ok() and f.inventory.stock(&"unknown").is_empty(), "Неизвестный продукт изменил модель")
	_expect(not f.inventory.consume(&"bad", &"cheese_lavash", 0.5).is_ok(), "Списан дробный лист")
	_expect(not f.inventory.consume(&" ", &"chicken", 1.0).is_ok() and not f.economy.record_revenue(&"", 10.0).is_ok(), "Операция без ID принята")
	_expect(f.economy.entries().is_empty() and f.inventory.stock(&"chicken")["remaining"] == 700.0, "Отказ оставил частичное изменение состояния")
	f.inventory.consume(&"bad", &"chicken", 10.0)
	_expect(f.economy.entries().size() == 1, "Отклонённая операция навсегда заняла ID")
	_expect(not f.inventory.consume(&"bad", &"chicken", 20.0).is_ok(), "Конфликтный ID повторно списал продукт")
	_expect(not f.inventory.consume(&"bad", &"beef", 10.0).is_ok(), "ID переназначен другому продукту")
	_expect(not f.inventory.restore_recovered(&"bad", 10.0).is_ok() and not f.economy.record_revenue(&"bad", 10.0).is_ok(), "ID переназначен другому типу операции")
	_expect(f.economy.expenses == 3.5 and f.economy.revenue == 0.0 and f.inventory.stock(&"chicken")["remaining"] == 690.0 and f.inventory.recovered_amount == 0.0, "Конфликт изменил деньги или остатки")
	_expect(not f.inventory.consume(&"huge", &"plain_lavash", 1e308).is_ok() and f.economy.entries().size() == 1, "Переполнение стоимости принято частично")
	f.inventory.restore_recovered(&"huge-reserve", 1e308)
	_expect(not f.inventory.restore_recovered(&"overflow", 1e308).is_ok() and f.inventory.recovered_amount == 1e308, "Переполнение резерва изменило состояние")
	var money := EconomyService.new()
	money.record_revenue(&"huge", 1e308)
	_expect(not money.record_revenue(&"overflow", 1e308).is_ok() and money.revenue == 1e308 and money.entries().size() == 1, "Переполнение итоговой выручки принято")


func _test_precision_and_snapshots() -> void:
	var f := Fixture.new(_catalog)
	for index: int in range(1000):
		f.inventory.consume(StringName("step:%d" % index), &"chicken", 0.1)
	_near(f.inventory.stock(&"chicken")["remaining"], 600.0, "Дробные операции потеряли количество")
	_near(f.economy.expenses, 35.0, "Покадровое округление потеряло стоимость")
	var snapshot: Dictionary = f.inventory.stock(&"chicken")
	snapshot["remaining"] = -100.0
	var entries: Array[Dictionary] = f.economy.entries()
	entries[0]["expense"] = 999.0
	entries.clear()
	var replay: EconomyService.Result = f.inventory.consume(&"step:0", &"chicken", 0.1)
	replay.entry["amount"] = 999.0
	_expect(f.economy.entries().size() == 1000 and f.inventory.consume(&"step:0", &"chicken", 0.1).entry["amount"] == 0.1, "Публичный снимок изменил журнал или результат повтора")
	_near(f.economy.expenses, 35.0, "Публичный журнал изменил расходы")
	_near(f.inventory.stock(&"chicken")["remaining"], 600.0, "Публичный снимок изменил запас")
	var independent := Fixture.new(_catalog)
	_expect(independent.inventory.stock(&"chicken")["remaining"] == 700.0 and independent.economy.expenses == 0.0, "Один экземпляр изменил другой")
	var copy := ResourceLoader.load(GameDataCatalog.DEFAULT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GameDataCatalog
	var isolated := Fixture.new(copy)
	copy.find_ingredient(&"chicken").cost_per_portion.value = 999.0
	copy.find_ingredient(&"chicken").initial_stock.value = 999.0
	isolated.inventory.consume(&"snapshot", &"chicken", 100.0)
	_expect(isolated.economy.expenses == 35.0 and isolated.inventory.stock(&"chicken")["remaining"] == 600.0, "Рабочее состояние зависит от дальнейшей мутации определения")
	_expect(_catalog.find_ingredient(&"chicken").initial_stock.value == 7.0, "Тесты или расход изменили исходный ресурс")


func _test_setup_validation() -> void:
	_expect(not InventoryService.create(null, EconomyService.new()).is_valid() and not InventoryService.create(_catalog, null).is_valid(), "Создана модель без зависимостей")
	var used := EconomyService.new()
	used.record_revenue(&"used", 1.0)
	_expect(not InventoryService.create(_catalog, used).is_valid(), "Новые остатки соединены со старым журналом")
	var copy := ResourceLoader.load(GameDataCatalog.DEFAULT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GameDataCatalog
	copy.find_ingredient(&"cheese_lavash").initial_stock.value = 0.5
	_expect(not InventoryService.create(copy, EconomyService.new()).is_valid(), "Допущен дробный начальный лист")
	copy.find_ingredient(&"cheese_lavash").initial_stock.value = 0.0
	var zero := Fixture.new(copy)
	_expect(not zero.inventory.consume(&"zero", &"cheese_lavash", 1.0).is_ok(), "Нулевой начальный запас дал лист")
	copy.find_ingredient(&"chicken").initial_stock.value = 1e308
	_expect(not InventoryService.create(copy, EconomyService.new()).is_valid(), "Начальный запас переполнился при переводе норм в единицы")


func _test_lifecycle() -> void:
	if change_scene_to_file("res://game/shift/shift.tscn") != OK:
		_expect(false, "Не открылась игровая сцена")
		return
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	_expect(shift.inventory != null and shift.economy != null and shift.inventory.stock(&"chicken")["remaining"] == 700.0, "Сцена не создала свежие запасы")
	var area: KitchenFocusArea = shift.get_node("World/Kitchen/Stations").find_children("*", "Area3D", true, false)[0] as KitchenFocusArea
	shift.interaction.select_station(area)
	_expect(shift.economy.entries().is_empty(), "Выбор станции списал продукт до нанесения")
	shift.inventory.consume(&"session:use", &"chicken", 100.0)
	shift.inventory.restore_recovered(&"session:reserve", 100.0)
	shift.session.start_shift()
	shift.session.pause()
	_expect(shift.inventory.stock(&"chicken")["remaining"] == 600.0 and shift.economy.expenses == 35.0, "Пауза сбросила остатки или расходы")
	if change_scene_to_file("res://game/ui/main_menu.tscn") != OK:
		_expect(false, "Не открылось меню")
		return
	await process_frame
	await process_frame
	_expect(not paused, "Выход из смены сохранил паузу")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var fresh := current_scene as ShiftController
	_expect(fresh.economy.entries().is_empty() and fresh.inventory.recovered_amount == 0.0 and fresh.inventory.stock(&"chicken")["remaining"] == 700.0, "Новая смена сохранила расходы, резерв или остатки")
	_expect(fresh.inventory.consume(&"session:use", &"chicken", 100.0).status == EconomyService.Status.APPLIED, "Новая смена наследует старые ID операций")


func _near(actual: float, expected: float, message: String) -> void:
	_expect(absf(actual - expected) < 1e-8, "%s: %.12f вместо %.12f" % [message, actual, expected])


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
