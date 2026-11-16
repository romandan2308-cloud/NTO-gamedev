class_name GenerationRules
extends Resource

@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#14-предлагаемый-баланс"
@export var sizes: Array[StringName] = [&"small", &"medium", &"large"]
@export var size_weights := PackedFloat64Array([0.25, 0.5, 0.25])
@export var meat_weights: Dictionary = {&"chicken": 0.45, &"beef": 0.35, &"mystery_filling": 0.2}
@export var cheese_lavash_weight: float = 0.35
@export var min_addons: int = 1
@export var max_addons: int = 3
