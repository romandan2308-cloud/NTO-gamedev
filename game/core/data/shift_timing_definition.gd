class_name ShiftTimingDefinition
extends Resource

@export var close_after: DesignValue
@export var finish_after: DesignValue


func validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = DesignValue.required_errors(close_after, "shift_timing.close_after", &"seconds", true)
	errors.append_array(DesignValue.required_errors(finish_after, "shift_timing.finish_after", &"seconds", true))
	if errors.is_empty() and close_after.value >= finish_after.value:
		errors.append("shift_timing: закрытие приёма должно предшествовать окончанию смены")
	return errors
