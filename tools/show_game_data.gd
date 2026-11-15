extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var result: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	if not result.is_valid():
		for error: String in result.errors:
			push_error(error)
		quit(1)
		return
	var catalog: GameDataCatalog = result.catalog
	print("| ID | Продукт | Норма | Стоимость нормы | Добавка к цене | Начальный запас |")
	print("| --- | --- | --- | --- | --- | --- |")
	for ingredient: IngredientDefinition in catalog.ingredients:
		var stock: String = "∞ [%s]" % ingredient.definition_status if ingredient.unlimited else _format(ingredient.initial_stock)
		print("| %s | %s | %s | %s | %s | %s |" % [ingredient.id, ingredient.display_name, _format(ingredient.base_amount), _format(ingredient.cost_per_portion), _format(ingredient.price_addition), stock])
	print("\nРазмеры (коэффициенты применяются к начинке и соусу):")
	for size: PortionSizeDefinition in catalog.sizes:
		print("%s (%s): %s" % [size.id, size.display_name, _format(size.multiplier)])
	print("\nОбщие параметры:")
	for field: String in ["base_work_price", "ingredient_application_seconds", "sauce_application_seconds", "recovered_meat_amount"]:
		print("%s: %s" % [field, _format(catalog.balance.get(field) as DesignValue)])
	print("\nVALID: каталог загружен, ошибок данных нет")
	quit(0)


func _format(parameter: DesignValue) -> String:
	return "%s %s [%s]" % [String.num(parameter.value), parameter.unit, parameter.status]
