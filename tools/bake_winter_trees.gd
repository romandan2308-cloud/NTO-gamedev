extends SceneTree
## Run after the editor imports the project:
## godot --headless --path . --script res://tools/bake_winter_trees.gd

const OUTPUT := "res://assets/models/street/trees/"
const ASH := preload("res://addons/cosmo_tree_gen/presets/ash.tres")
const BARK := preload("res://addons/cosmo_tree_gen/materials/bark.tres")
const LEAVES := preload("res://addons/cosmo_tree_gen/shaders/leaves.gdshader")
const SPRUCE_BOUGH := preload("res://assets/models/street/trees/spruce_bough.png")


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	var spruce := _spruce()
	spruce.noise_seed = 251
	var error := _save_mesh(spruce, "spruce")
	spruce.free()
	if error != OK:
		quit(1)
		return

	var ash := CosmoTreeGen.new()
	ash.auto_generate = false
	ash.apply_preset(ASH)
	ash.noise_seed = 304
	ash.create_foliage = false
	ash.foliage_params.type = CosmoFoliageParams.Type.NONE
	ash.trunk_params.radius_bottom = 0.21
	ash.trunk_params.lean = 0.22
	ash.trunk_material = _bark(Color("#a69f97"))
	error = _save_mesh(ash, "ash")
	ash.free()
	quit(0 if error == OK else 1)


func _spruce() -> CosmoTreeGen:
	var tree := CosmoTreeGen.new()
	tree.auto_generate = false
	tree.trunk_params.height = 5.1
	tree.trunk_params.radius_bottom = 0.16
	tree.trunk_params.radius_top = 0.012
	tree.trunk_params.lean = 0.065
	tree.trunk_material = _bark(Color("#888079"))

	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 0.92))
	taper.add_point(Vector2(0.13, 1.0))
	taper.add_point(Vector2(0.46, 0.67))
	taper.add_point(Vector2(0.78, 0.26))
	taper.add_point(Vector2(1.0, 0.035))
	var boughs := CosmoBranchLevel.new()
	boughs.count = 24
	boughs.start = 0.14
	boughs.end = 0.985
	boughs.angle = 93.0
	boughs.length = 0.23
	boughs.length_curve = taper
	boughs.gnarl = 0.14
	boughs.up_force = 0.18
	boughs.radius = 0.37

	var tips := CosmoBranchLevel.new()
	tips.count = 3
	tips.start = 0.18
	tips.end = 0.93
	tips.angle = 36.0
	tips.length = 0.37
	tips.gnarl = 0.13
	tips.segments = 2
	tips.up_force = 0.21
	tips.radius = 0.31
	tips.terminal = true
	tree.branch_levels = [boughs, tips]

	var foliage := tree.foliage_params
	foliage.type = CosmoFoliageParams.Type.LEAVES
	foliage.leaf_count = 3
	foliage.leaf_start = 0.04
	foliage.leaf_tip = true
	foliage.leaf_size = 0.82
	foliage.leaf_size_variance = 0.28
	foliage.leaf_length_influence = 0.72
	foliage.leaf_angle = 27.0

	var material := ShaderMaterial.new()
	material.shader = LEAVES
	material.set_shader_parameter("albedo_texture", SPRUCE_BOUGH)
	material.set_shader_parameter("alpha_scissor_threshold", 0.42)
	material.set_shader_parameter("backlight", Color("#576c65"))
	material.set_shader_parameter("wind_strength", 0.018)
	tree.foliage_material = material
	return tree


func _bark(color: Color) -> StandardMaterial3D:
	var material := BARK.duplicate() as StandardMaterial3D
	material.albedo_color = color
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material


func _save_mesh(tree: CosmoTreeGen, file_name: String) -> Error:
	root.add_child(tree)
	var meshes := tree.get_meshes()
	if meshes.size() != 1:
		push_error("Expected one combined mesh for %s, got %s" % [file_name, meshes.size()])
		return ERR_INVALID_DATA
	var mesh := meshes[0].mesh
	mesh.resource_name = file_name.capitalize()
	var path := OUTPUT.path_join(file_name + ".res")
	var error := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("Could not save %s: %s" % [path, error_string(error)])
	else:
		print("%s: %s" % [path, mesh.get_aabb()])
	return error
