class_name DraftGeometryRules
extends Resource

# Provisional: метры сцены, игровые единицы начинки, доли поверхности.
@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#4-нанесение-начинки-и-сворачивание"
@export var edge_band: float = 0.12
@export var edge_volume_limit: float = 0.05
@export var height_per_unit: float = 0.004
@export var max_height: float = 0.16
@export var spatula_units_per_second: float = 60.0

# Минимум в ячейке для видимого следа соуса, game_units (provisional).
@export var sauce_visible_minimum: float = 0.05

# Длительность одного сгиба, seconds (provisional).
@export var fold_seconds: float = 0.45
