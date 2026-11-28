extends RefCounted

static func material(color: Color) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = preload("res://assets/materials/winter_light_halo.gdshader")
	result.set_shader_parameter("tint", color)
	return result


static func add(parent: Node3D, at: Vector3, diameter: float, glow: Material) -> void:
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * diameter
	disc.material = glow
	var halo := MeshInstance3D.new()
	halo.mesh = disc
	halo.position = at
	halo.layers = 2
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(halo)
