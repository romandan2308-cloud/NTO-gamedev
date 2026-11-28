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


static func piece_size(ingredient: StringName) -> Vector3:
	match ingredient:
		&"cucumber", &"pickled_cucumber":
			return Vector3(0.056, 0.011, 0.053)
		&"carrot", &"fries":
			return Vector3(0.068, 0.015, 0.018)
	return Vector3(0.052, 0.032, 0.049)


static func piece_mesh(ingredient: StringName) -> PrimitiveMesh:
	match ingredient:
		&"cucumber", &"pickled_cucumber":
			var slice := CylinderMesh.new()
			slice.top_radius = 0.5
			slice.bottom_radius = 0.5
			slice.height = 1.0
			slice.radial_segments = 24
			slice.rings = 0
			return slice
		&"chicken", &"beef", MYSTERY:
			var nugget := SphereMesh.new()
			nugget.radius = 0.5
			nugget.height = 1.0
			nugget.radial_segments = 6
			nugget.rings = 3
			return nugget
	return BoxMesh.new()


func mystery_light() -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = colors[MYSTERY]
	lamp.light_energy = 0.12
	lamp.omni_range = 0.46
	return lamp
