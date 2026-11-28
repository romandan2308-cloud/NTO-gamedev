extends RefCounted

## Recessed window openings on the street-facing wall of panel_house.glb.
const COLUMNS := [-3.60, -1.12, 1.12, 3.60]

static func install(houses: Node3D) -> ShaderMaterial:
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://assets/materials/apartment_glass.gdshader")
	var pane := QuadMesh.new()
	pane.material = glass
	for house: Node3D in houses.get_children():
		if not house.scene_file_path.ends_with("/panel_house.glb"):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = String(house.name).hash()
		var rooms := MultiMesh.new()
		rooms.transform_format = MultiMesh.TRANSFORM_3D
		rooms.use_custom_data = true
		rooms.mesh = pane
		rooms.instance_count = 20
		var count := 0
		for floor_index: int in 5:
			for x: float in COLUMNS:
				if (floor_index == 0 and x < 0.0) or rng.randf() > 0.43:
					continue
				var wide := absf(x) > 2.0
				var size := Vector3(1.61 if wide else 0.58, 1.08, 1.0)
				var at := Vector3(x, 2.83 + 2.40 * floor_index, -2.949 if wide else -2.974)
				rooms.set_instance_transform(count, Transform3D(Basis.from_scale(size), at))
				rooms.set_instance_custom_data(count, Color(rng.randf(), float(wide), rng.randf(), 1.0))
				count += 1
		rooms.visible_instance_count = count
		var windows := MultiMeshInstance3D.new()
		windows.name = "LitWindows"
		windows.multimesh = rooms
		windows.layers = 2
		windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		house.add_child(windows)
	return glass
