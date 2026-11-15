class_name BalanceDefinition
extends Resource

@export var base_size_id: StringName = &"medium"
@export_enum("approved", "provisional") var status: String = "provisional"
@export var source: String = ""
@export var base_work_price: DesignValue
@export var ingredient_application_seconds: DesignValue
@export var sauce_application_seconds: DesignValue
@export var recovered_meat_amount: DesignValue


func validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = DesignValue.metadata_errors(status, source, "balance")
	if String(base_size_id).is_empty():
		errors.append("balance.base_size_id: отсутствует ID базового размера")
	errors.append_array(DesignValue.required_errors(base_work_price, "balance.base_work_price", &"money_units"))
	errors.append_array(DesignValue.required_errors(ingredient_application_seconds, "balance.ingredient_application_seconds", &"seconds", true))
	errors.append_array(DesignValue.required_errors(sauce_application_seconds, "balance.sauce_application_seconds", &"seconds", true))
	errors.append_array(DesignValue.required_errors(recovered_meat_amount, "balance.recovered_meat_amount", &"game_units", true))
	return errors
