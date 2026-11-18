class_name IngredientPalette
extends Resource

const MYSTERY: StringName = &"mystery_filling"

@export var status: String = "provisional"
@export var source: String = "T13: временная палитра примитивов Godot"
@export var colors: Dictionary = {}


func tint(material: StandardMaterial3D, id: StringName) -> void:
	material.albedo_color = colors.get(id, Color.MAGENTA)
	if id == MYSTERY:
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 0.85


func mystery_light() -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = colors[MYSTERY]
	lamp.light_energy = 0.12
	lamp.omni_range = 0.46
	return lamp
