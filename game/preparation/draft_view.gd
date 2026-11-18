class_name DraftView
extends Node3D

var _sheet: MeshInstance3D
var _filling := FillingView.new()
var _sheet_material := StandardMaterial3D.new()
var _crust: ShaderMaterial
var _rolled: MeshInstance3D
var _pick: KitchenFocusArea
var _pick_shape: BoxShape3D
var _flaps: Array[Node3D] = []
var _number: Label3D


func _init() -> void:
	_sheet = MeshInstance3D.new()
	_sheet.name = "Lavash"
	var sheet_mesh := BoxMesh.new()
	sheet_mesh.size = Vector3(PreparationService.LAVASH_SIZE.x, 0.018, PreparationService.LAVASH_SIZE.y)
	_sheet.mesh = sheet_mesh
	_sheet.material_override = _sheet_material
	add_child(_sheet)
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
	_number.name = "OrderNumber"
	_number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_number.font_size = 32
	_number.position.y = 0.36
	add_child(_number)
	for index: int in range(3):
		var hinge := Node3D.new()
		hinge.position = Vector3(-0.62 if index == 0 else 0.62 if index == 1 else 0.0, 0.012, 0.37 if index == 2 else 0.0)
		var flap := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.30, 0.012, 0.74) if index < 2 else Vector3(0.64, 0.012, 0.25)
		flap.mesh = mesh
		flap.material_override = _sheet_material
		flap.position = Vector3(0.15 if index == 0 else -0.15 if index == 1 else 0.0, 0.0, -0.125 if index == 2 else 0.0)
		hinge.add_child(flap)
		add_child(hinge)
		_flaps.append(hinge)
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


func sync(state: Dictionary, pour_from: Vector2 = Vector2.INF) -> void:
	visible = not state.is_empty()
	if not visible:
		return
	_sheet_material.albedo_color = Color(0.70, 0.55, 0.32) if state.lavash_id == &"plain_lavash" else Color(0.75, 0.46, 0.10)
	_crust.set_shader_parameter("base_color", _sheet_material.albedo_color)
	_crust.set_shader_parameter("heat", clampf(state.heat / state.heat_target,0.0,1.0))
	_crust.set_shader_parameter("overheat", 1.0 if state.readiness == DishModel.Readiness.BURNT else clampf(state.seconds_after_ready / SatisfactionModel.DEFAULT_RULES.burn_window.value,0.0,1.0))
	var rolled: bool = state.readiness != DishModel.Readiness.ASSEMBLING
	_pick.station_id = StringName("dish:%s" % state.id)
	_pick.position.y = 0.18 if rolled else 0.04
	_pick_shape.size = Vector3(0.86, 0.34, 0.34) if rolled else Vector3(1.24, 0.08, 0.74)
	_pick.set_meta("rolled", rolled)
	_pick.set_meta("held", state.location_id == &"held")
	_pick.set_meta("on_floor", state.location_id in [&"falling", &"floor"])
	var progress: float = 1.0 - state.fold_remaining / DishModel.GEOMETRY.fold_seconds if state.fold_remaining > 0.0 else 0.0
	for index: int in range(_flaps.size()):
		var fraction: float = 1.0 if state.fold_step > index else progress if state.fold_step == index else 0.0
		_flaps[index].visible = not rolled and fraction > 0.0
		_flaps[index].rotation = Vector3(fraction * PI * 0.85 if index == 2 else 0.0, 0.0, fraction * PI * 0.85 * (1.0 if index == 0 else -1.0) if index < 2 else 0.0)
	_sheet.visible = not rolled
	_rolled.visible = rolled or (state.fold_step == 3 and state.fold_remaining > 0.0)
	_rolled.scale = Vector3(1.0, 1.0 if rolled else maxf(0.1, progress), 1.15 if state.untidy_fold else 1.0)
	_number.visible = rolled or state.location_id in [&"held", &"falling", &"floor"]
	_number.text = "№%s" % state.order_id
	if state.readiness == DishModel.Readiness.COOKED:
		_sheet_material.albedo_color = Color(0.42, 0.23, 0.07)
	elif state.readiness == DishModel.Readiness.BURNT:
		_sheet_material.albedo_color = Color(0.06, 0.035, 0.02)
	_filling.sync(state, not rolled, pour_from)


func set_carry_mode(enabled: bool) -> void:
	if _pick != null:
		_pick.collision_layer = 2 if visible and not _pick.get_meta("held", false) and (enabled or _pick.get_meta("rolled", false) or _pick.get_meta("on_floor", false)) else 0


func filling_top() -> float:
	return _filling.settled_top
