class_name DesignValue
extends Resource

@export var value: float = 0.0
@export var unit: StringName = &""
@export_enum("approved", "provisional") var status: String = "provisional"
@export var source: String = ""


func validation_errors(context: String, expected_unit: StringName, positive: bool = false) -> PackedStringArray:
	var errors: PackedStringArray = metadata_errors(status, source, context)
	if not is_finite(value) or value < 0.0 or (positive and value == 0.0):
		errors.append("%s: требуется конечное %s число" % [context, "положительное" if positive else "неотрицательное"])
	if unit != expected_unit:
		errors.append("%s: ожидается единица %s, получена %s" % [context, expected_unit, unit])
	return errors


static func required_errors(parameter: DesignValue, context: String, expected_unit: StringName, positive: bool = false) -> PackedStringArray:
	if parameter == null:
		return PackedStringArray(["%s: отсутствует параметр" % context])
	return parameter.validation_errors(context, expected_unit, positive)


static func metadata_errors(decision_status: String, decision_source: String, context: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if decision_status not in ["approved", "provisional"]:
		errors.append("%s: неизвестный статус %s" % [context, decision_status])
	if decision_source.strip_edges().is_empty():
		errors.append("%s: не указан источник" % context)
	return errors
