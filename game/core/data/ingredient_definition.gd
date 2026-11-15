class_name IngredientDefinition
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export_enum("meat", "addon", "lavash", "sauce") var category: String = "meat"
@export var unlimited: bool = false
@export_enum("approved", "provisional") var definition_status: String = "provisional"
@export var source: String = ""
@export var base_amount: DesignValue
@export var cost_per_portion: DesignValue
@export var price_addition: DesignValue
# Для бесконечного источника числовой запас не задаётся.
@export var initial_stock: DesignValue


func validation_errors() -> PackedStringArray:
	var context: String = "ingredient[%s]" % id
	var errors: PackedStringArray = DesignValue.metadata_errors(definition_status, source, context)
	if not String(id).is_valid_identifier():
		errors.append("%s: отсутствует или недопустим ID" % context)
	if display_name.strip_edges().is_empty():
		errors.append("%s: отсутствует название" % context)
	if category not in ["meat", "addon", "lavash", "sauce"]:
		errors.append("%s: неизвестная категория %s" % [context, category])
	var amount_unit: StringName = &"sheet" if category == "lavash" else &"game_units"
	errors.append_array(DesignValue.required_errors(base_amount, context + ".base_amount", amount_unit, true))
	errors.append_array(DesignValue.required_errors(cost_per_portion, context + ".cost_per_portion", &"money_units"))
	errors.append_array(DesignValue.required_errors(price_addition, context + ".price_addition", &"money_units"))
	if unlimited:
		if initial_stock != null:
			errors.append("%s.initial_stock: у бесконечного источника не должно быть числового запаса" % context)
	else:
		var stock_unit: StringName = &"sheet" if category == "lavash" else &"portion"
		errors.append_array(DesignValue.required_errors(initial_stock, context + ".initial_stock", stock_unit))
	return errors
