class_name DraftView
extends Node3D

var _sheet: MeshInstance3D
var _portions: MultiMeshInstance3D
var _sheet_material := StandardMaterial3D.new()
var _rolled: MeshInstance3D
var _number: Label3D
var _layers: Dictionary[StringName, MultiMeshInstance3D] = {}
const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")


func _init() -> void:
	_sheet = MeshInstance3D.new()
	_sheet.name = "Lavash"
	var sheet_mesh := BoxMesh.new()
	sheet_mesh.size = Vector3(PreparationService.LAVASH_SIZE.x, 0.018, PreparationService.LAVASH_SIZE.y)
	_sheet.mesh = sheet_mesh
	_sheet.material_override = _sheet_material
	add_child(_sheet)
	_portions = MultiMeshInstance3D.new()
	_portions.name = "Portions"
	var meat := StandardMaterial3D.new()
	meat.albedo_color = Color(0.26, 0.10, 0.025)
	meat.roughness = 0.95
	var portion_mesh := BoxMesh.new()
	portion_mesh.material = meat
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = portion_mesh
	instances.instance_count = PreparationService.COLUMNS * PreparationService.ROWS
	instances.visible_instance_count = 0
	_portions.multimesh = instances
	add_child(_portions)
	_layers[PreparationService.MEAT_ID] = _portions
	_rolled = MeshInstance3D.new()
	_rolled.name = "Rolled"
	var roll := CylinderMesh.new()
	roll.top_radius = 0.16
	roll.bottom_radius = 0.16
	roll.height = 0.82
	roll.radial_segments = 12
	_rolled.mesh = roll
	_rolled.material_override = _sheet_material
	_rolled.rotation.z = PI / 2.0
	_rolled.position.y = 0.145
	add_child(_rolled)
	_number = Label3D.new()
	_number.name = "OrderNumber"
	_number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_number.font_size = 32
	_number.position.y = 0.36
	add_child(_number)
	visible = false


func sync(state: Dictionary) -> void:
	visible = not state.is_empty()
	if not visible:
		return
	_sheet_material.albedo_color = Color(0.70, 0.55, 0.32) if state.lavash_id == &"plain_lavash" else Color(0.75, 0.46, 0.10)
	var rolled: bool = state.readiness != DishModel.Readiness.ASSEMBLING
	_sheet.visible = not rolled
	_portions.visible = not rolled
	_rolled.visible = rolled
	_number.visible = rolled
	_number.text = "№%s" % state.order_id
	if state.readiness == DishModel.Readiness.COOKED:
		_sheet_material.albedo_color = Color(0.42, 0.23, 0.07)
	elif state.readiness == DishModel.Readiness.BURNT:
		_sheet_material.albedo_color = Color(0.06, 0.035, 0.02)
	for view: MultiMeshInstance3D in _layers.values():
		view.visible = not rolled
		view.multimesh.visible_instance_count = 0
	var heights := PackedFloat64Array()
	heights.resize(PreparationService.COLUMNS * PreparationService.ROWS)
	for sauce_pass: bool in [false, true]:
		for ingredient: StringName in state.layers:
			var sauce: bool = state.categories[ingredient] == &"sauce"
			if sauce != sauce_pass:
				continue
			if not _layers.has(ingredient):
				_layers[ingredient] = _make_layer(ingredient)
			var view: MultiMeshInstance3D = _layers[ingredient]
			view.visible = not rolled
			var count: int = 0
			var cells: PackedFloat64Array = state.layers[ingredient]
			for cell: int in range(cells.size()):
				if cells[cell] <= 0.0 or (sauce and cells[cell] < DishModel.GEOMETRY.sauce_visible_minimum):
					continue
				var x: float = (float(cell % PreparationService.COLUMNS) + 0.5) / PreparationService.COLUMNS - 0.5
				var z: float = (floorf(float(cell) / PreparationService.COLUMNS) + 0.5) / PreparationService.ROWS - 0.5
				var density: float = clampf(sqrt(cells[cell] / 8.0), 0.15, 1.0)
				var height: float = 0.008 if sauce else maxf(0.01, cells[cell] * DishModel.GEOMETRY.height_per_unit)
				var width: float = 0.125 if sauce else 0.125 * density
				var depth: float = 0.095 if sauce else 0.095 * density
				if ingredient == &"carrot":
					width *= 0.3
				elif ingredient == &"fries":
					width *= 0.5
				var basis := Basis.IDENTITY.scaled(Vector3(width, height, depth))
				view.multimesh.set_instance_transform(count, Transform3D(basis, Vector3(x * PreparationService.LAVASH_SIZE.x, 0.01 + heights[cell] + height / 2.0, z * PreparationService.LAVASH_SIZE.y)))
				heights[cell] += height
				count += 1
			view.multimesh.visible_instance_count = count


func _make_layer(ingredient: StringName) -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.name = String(ingredient)
	var material := StandardMaterial3D.new()
	material.albedo_color = PALETTE.colors.get(ingredient, Color.MAGENTA)
	material.roughness = 0.85
	var mesh: PrimitiveMesh
	if ingredient in [&"cucumber", &"pickled_cucumber"]:
		var slice := CylinderMesh.new()
		slice.top_radius = 0.5
		slice.bottom_radius = 0.5
		slice.height = 1.0
		slice.radial_segments = 10
		mesh = slice
	else:
		mesh = BoxMesh.new()
	mesh.material = material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = PreparationService.COLUMNS * PreparationService.ROWS
	instances.visible_instance_count = 0
	view.multimesh = instances
	add_child(view)
	return view
