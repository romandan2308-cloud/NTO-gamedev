class_name SatisfactionRules
extends Resource

@export var initial_score: DesignValue
@export var composition_mismatch: DesignValue
@export var meat_replacement: DesignValue
@export var composition_cap: DesignValue
@export var quantity_tolerance: DesignValue
@export var quantity_saturation: DesignValue
@export var quantity_per_ingredient: DesignValue
@export var quantity_cap: DesignValue
@export var folding: DesignValue
@export var fall: DesignValue
@export var fall_cap: DesignValue
@export var sauce_cap: DesignValue
@export var undercooked_cap: DesignValue
@export var overcooked_cap: DesignValue
@export var burn_window: DesignValue
@export var cooling_grace: DesignValue
@export var cooling_window: DesignValue
@export var cooling_cap: DesignValue
@export var waiting_grace: DesignValue
@export var waiting_cap: DesignValue
@export var neighbour_multiplier: DesignValue
@export var crispy_multiplier: DesignValue
@export var patience_score_cap: DesignValue
@export var success_threshold: DesignValue


func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	errors.append_array(DesignValue.required_errors(initial_score, "scoring.initial_score", &"score"))
	errors.append_array(DesignValue.required_errors(composition_mismatch, "scoring.composition_mismatch", &"score"))
	errors.append_array(DesignValue.required_errors(meat_replacement, "scoring.meat_replacement", &"score"))
	errors.append_array(DesignValue.required_errors(composition_cap, "scoring.composition_cap", &"score"))
	errors.append_array(DesignValue.required_errors(quantity_tolerance, "scoring.quantity_tolerance", &"ratio"))
	errors.append_array(DesignValue.required_errors(quantity_saturation, "scoring.quantity_saturation", &"ratio"))
	errors.append_array(DesignValue.required_errors(quantity_per_ingredient, "scoring.quantity_per_ingredient", &"score"))
	errors.append_array(DesignValue.required_errors(quantity_cap, "scoring.quantity_cap", &"score"))
	errors.append_array(DesignValue.required_errors(folding, "scoring.folding", &"score"))
	errors.append_array(DesignValue.required_errors(fall, "scoring.fall", &"score"))
	errors.append_array(DesignValue.required_errors(fall_cap, "scoring.fall_cap", &"score"))
	errors.append_array(DesignValue.required_errors(sauce_cap, "scoring.sauce_cap", &"score"))
	errors.append_array(DesignValue.required_errors(undercooked_cap, "scoring.undercooked_cap", &"score"))
	errors.append_array(DesignValue.required_errors(overcooked_cap, "scoring.overcooked_cap", &"score"))
	errors.append_array(DesignValue.required_errors(burn_window, "scoring.burn_window", &"seconds"))
	errors.append_array(DesignValue.required_errors(cooling_grace, "scoring.cooling_grace", &"seconds"))
	errors.append_array(DesignValue.required_errors(cooling_window, "scoring.cooling_window", &"seconds"))
	errors.append_array(DesignValue.required_errors(cooling_cap, "scoring.cooling_cap", &"score"))
	errors.append_array(DesignValue.required_errors(waiting_grace, "scoring.waiting_grace", &"seconds"))
	errors.append_array(DesignValue.required_errors(waiting_cap, "scoring.waiting_cap", &"score"))
	errors.append_array(DesignValue.required_errors(neighbour_multiplier, "scoring.neighbour_multiplier", &"ratio"))
	errors.append_array(DesignValue.required_errors(crispy_multiplier, "scoring.crispy_multiplier", &"ratio"))
	errors.append_array(DesignValue.required_errors(patience_score_cap, "scoring.patience_score_cap", &"score"))
	errors.append_array(DesignValue.required_errors(success_threshold, "scoring.success_threshold", &"score"))
	if not errors.is_empty():
		return errors
	if quantity_tolerance.value >= quantity_saturation.value or quantity_saturation.value > 1.0:
		errors.append("scoring: неверные границы допуска количества")
	if burn_window.value <= 0.0 or cooling_window.value <= 0.0:
		errors.append("scoring: окна должны быть положительными")
	if initial_score.value != 100.0 or patience_score_cap.value > initial_score.value or success_threshold.value > initial_score.value:
		errors.append("scoring: неверный диапазон оценок")
	return errors
