class_name IngredientPalette
extends Resource

const MYSTERY: StringName = &"mystery_filling"

const FOOD_TEXTURES := {
	&"chicken": preload("res://assets/textures/kitchen/chicken.jpg"),
	&"beef": preload("res://assets/textures/kitchen/beef.jpg"),
	&"cucumber": preload("res://assets/textures/kitchen/cucumber.jpg"),
	&"pickled_cucumber": preload("res://assets/textures/kitchen/pickle.jpg"),
	&"carrot": preload("res://assets/textures/kitchen/carrot.jpg"),
	&"fries": preload("res://assets/textures/kitchen/fries.jpg"),
}

@export var status: String = "provisional"
@export var source: String = "T13: временная палитра примитивов Godot"
@export var colors: Dictionary = {}


func tint(material: StandardMaterial3D, id: StringName) -> void:
	material.albedo_color = colors.get(id, Color.MAGENTA)
	if id == MYSTERY:
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 0.85


func food_material(id: StringName) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	if FOOD_TEXTURES.has(id):
		material.albedo_texture = FOOD_TEXTURES[id]
		material.albedo_color = Color(0.77, 0.77, 0.77)
		material.roughness = 0.32 if id in [&"cucumber", &"pickled_cucumber"] else 0.74
	else:
		tint(material, id)
	return material


func mystery_light() -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = colors[MYSTERY]
	lamp.light_energy = 0.12
	lamp.omni_range = 0.46
	return lamp
