class_name PortionSizeDefinition
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export_enum("approved", "provisional") var definition_status: String = "provisional"
@export var source: String = ""
@export var multiplier: DesignValue


func validation_errors() -> PackedStringArray:
	var context: String = "size[%s]" % id
	var errors: PackedStringArray = DesignValue.metadata_errors(definition_status, source, context)
	if not String(id).is_valid_identifier():
		errors.append("%s: отсутствует или недопустим ID" % context)
	if display_name.strip_edges().is_empty():
		errors.append("%s: отсутствует название" % context)
	errors.append_array(DesignValue.required_errors(multiplier, context + ".multiplier", &"ratio", true))
	return errors
