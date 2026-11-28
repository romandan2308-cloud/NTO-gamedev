class_name DraftView
extends Node3D

const SIDE_WIDTH: float = 0.30
const FRONT_DEPTH: float = 0.25
const SHEET_THICKNESS: float = 0.018

var _sheet := Node3D.new()
var _filling := FillingView.new()
var _panels: Array[MeshInstance3D] = []
var _bend: Vector2 = Vector2.ZERO
var _bend_target: Vector2 = Vector2.ZERO
var _lavash_id: StringName
var _crust: ShaderMaterial
var _rolled: MeshInstance3D
var _pick: KitchenFocusArea
var _pick_shape: BoxShape3D
var _flaps: Array[Node3D] = []
var _number: Label3D


func _init() -> void:
	_sheet.name = "Lavash"
	add_child(_sheet)
	var size: Vector2 = PreparationService.LAVASH_SIZE
	var center_width: float = size.x - 2.0 * SIDE_WIDTH
	var center_depth: float = size.y - FRONT_DEPTH
	_add_lavash_panel(_sheet, Vector2(center_width, center_depth), Vector3(0.0, 0.0, -FRONT_DEPTH * 0.5))
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position.x = side * center_width * 0.5
		_sheet.add_child(hinge)
		_add_lavash_panel(hinge, Vector2(SIDE_WIDTH, size.y), Vector3(side * SIDE_WIDTH * 0.5, 0.0, 0.0))
		_flaps.append(hinge)
	var front := Node3D.new()
	front.position.z = size.y * 0.5 - FRONT_DEPTH
	_sheet.add_child(front)
	_add_lavash_panel(front, Vector2(center_width, FRONT_DEPTH), Vector3(0.0, 0.0, FRONT_DEPTH * 0.5))
	_flaps.append(front)
	_filling.name = "Filling"
	add_child(_filling)
	_rolled = MeshInstance3D.new()
	_rolled.name = "Rolled"
	var roll := CylinderMesh.new()
	roll.top_radius = 0.16
	roll.bottom_radius = 0.16
	roll.height = 0.82
	roll.radial_segments = 12
	_rolled.mesh = roll
	_crust = ShaderMaterial.new()
	_crust.shader = preload("res://assets/materials/crust.gdshader")
	_rolled.material_override = _crust
	_rolled.rotation.z = PI / 2.0
	_rolled.position.y = 0.145
	add_child(_rolled)
	_number = Label3D.new()
	_number.font = ThemeDB.fallback_font
	_number.name = "OrderNumber"
	_number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_number.font_size = 32
	_number.position.y = 0.36
	add_child(_number)
	_pick = KitchenFocusArea.new()
	_pick.name = "PickArea"
	_pick.view_id = &"overview"
	_pick.collision_layer = 0
	_pick.collision_mask = 0
	_pick.monitoring = false
	var collision := CollisionShape3D.new()
	_pick_shape = BoxShape3D.new()
	collision.shape = _pick_shape
	_pick.add_child(collision)
	add_child(_pick)
	visible = false
	set_process(false)


func sync(state: Dictionary, pour_from: Vector2 = Vector2.INF) -> void:
	visible = not state.is_empty()
	if not visible:
		return
	if _lavash_id != state.lavash_id:
		_lavash_id = state.lavash_id
		var tint := Color(0.70, 0.55, 0.32) if _lavash_id == &"plain_lavash" else Color(0.75, 0.46, 0.10)
		_crust.set_shader_parameter("base_color", tint)
		for panel: MeshInstance3D in _panels:
			(panel.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
	_crust.set_shader_parameter("heat", clampf(state.heat / state.heat_target,0.0,1.0))
	_crust.set_shader_parameter("overheat", 1.0 if state.readiness == DishModel.Readiness.BURNT else clampf(state.seconds_after_ready / SatisfactionModel.DEFAULT_RULES.burn_window.value,0.0,1.0))
	var rolled: bool = state.readiness != DishModel.Readiness.ASSEMBLING
	_pick.station_id = StringName("dish:%s" % state.id)
	_pick.position.y = 0.18 if rolled else 0.04
	_pick_shape.size = Vector3(0.86, 0.34, 0.34) if rolled else Vector3(1.24, 0.08, 0.74)
	_pick.set_meta("rolled", rolled)
	_pick.set_meta("held", state.location_id == &"held")
	_pick.set_meta("on_floor", state.location_id in [&"falling", &"floor"])
	_sync_folds(state, rolled)
	_bend_target = Vector2.ZERO if rolled else state.impact_bend
	set_process(not _bend.is_equal_approx(_bend_target))
	_number.visible = rolled or state.location_id in [&"held", &"falling", &"floor"]
	_number.text = "№%s" % state.order_id
	_filling.sync(state, not rolled, pour_from)


func _add_lavash_panel(parent: Node3D, size: Vector2, center: Vector3) -> void:
	var panel := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, SHEET_THICKNESS, size.y)
	mesh.subdivide_width = 8
	mesh.subdivide_depth = 8
	panel.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/materials/lavash_bend.gdshader")
	material.set_shader_parameter("flatbread", preload("res://assets/textures/kitchen/flatbread.jpg"))
	material.set_shader_parameter("half_size", PreparationService.LAVASH_SIZE * 0.5)
	panel.material_override = material
	panel.extra_cull_margin = 0.23
	panel.position = center
	parent.add_child(panel)
	_panels.append(panel)


func _process(delta: float) -> void:
	_bend = _bend.lerp(_bend_target, 1.0 - exp(-21.0 * delta))
	if _bend.distance_squared_to(_bend_target) < 0.0001:
		_bend = _bend_target
		set_process(false)
	_sync_bend()


func _sync_bend() -> void:
	for panel: MeshInstance3D in _panels:
		var to_sheet: Transform3D = panel.transform if panel.get_parent() == _sheet else panel.get_parent().transform * panel.transform
		var material := panel.material_override as ShaderMaterial
		material.set_shader_parameter("panel_to_sheet", to_sheet)
		material.set_shader_parameter("bend", _bend)


func _sync_folds(state: Dictionary, rolled: bool) -> void:
	var moving: bool = state.fold_remaining > 0.0
	var progress: float = 1.0 - state.fold_remaining / DishModel.GEOMETRY.fold_seconds if moving else 0.0
	var folds := Vector3.ZERO
	var shape_changed: bool = false
	for index: int in range(_flaps.size()):
		var fraction: float = 1.0 if state.fold_step > index else progress if state.fold_step == index else 0.0
		folds[index] = fraction
		var angle: float = fraction * PI * 0.88
		var hinge: Node3D = _flaps[index]
		var rotation := Vector3(-angle if index == 2 else 0.0, 0.0, -angle if index == 0 else angle if index == 1 else 0.0)
		shape_changed = shape_changed or not hinge.rotation.is_equal_approx(rotation)
		hinge.position.y = 0.015 * fraction
		hinge.rotation = rotation
	if shape_changed and not _bend.is_zero_approx():
		_sync_bend()
	var rolling: bool = state.fold_step == 3 and moving
	var wrap: float = 1.0 if rolled else progress if rolling else 0.0
	_sheet.visible = not rolled
	_sheet.scale.z = lerpf(1.0, 0.07, wrap)
	_sheet.position.z = 0.16 * wrap
	# Tuck the visible filling with the folded panels. The recipe stays in dish-local cells.
	var size: Vector2 = PreparationService.LAVASH_SIZE
	_filling.scale.x = 1.0 - (folds.x + folds.y) * SIDE_WIDTH / size.x
	_filling.scale.z = _sheet.scale.z * (1.0 - folds.z * FRONT_DEPTH / size.y)
	_filling.position.x = (folds.x - folds.y) * SIDE_WIDTH * 0.5
	_filling.position.z = _sheet.position.z - folds.z * FRONT_DEPTH * _sheet.scale.z * 0.5
	_rolled.visible = rolled or rolling
	_rolled.position = Vector3(0.0, lerpf(0.06, 0.145, wrap), 0.23 * (1.0 - wrap))
	var radius: float = lerpf(0.35, 1.0, wrap)
	_rolled.scale = Vector3(radius, lerpf(0.78, 1.0, wrap), radius * (1.15 if state.untidy_fold else 1.0))


func set_carry_mode(enabled: bool) -> void:
	if _pick != null:
		_pick.collision_layer = 2 if visible and not _pick.get_meta("held", false) and (enabled or _pick.get_meta("rolled", false) or _pick.get_meta("on_floor", false)) else 0


func filling_top() -> float:
	return _filling.settled_top


func sauce_landing(uv: Vector2) -> Vector3:
	return _filling.to_global(_filling.sauce_landing(uv))
