class_name SauceBottle
extends Node3D

const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")
const NOZZLE: Vector3 = Vector3(0, 0.455, 0)
const POUR_BASIS: Basis = Basis(Vector3.BACK, PI + 0.64)
var _reservoir: MeshInstance3D
var _jet: MeshInstance3D
var _capacity: float = 0.0
var _previous_portion: float = -1.0
var _rest: Transform3D


func configure(station: KitchenFocusArea, stock: Dictionary) -> void:
	_capacity = float(stock.get("remaining", 0.0))
	_rest = transform
	for part: String in ["Bottle", "Cap", "Nozzle"]:
		var original: MeshInstance3D = station.get_node(part)
		var copy := MeshInstance3D.new()
		copy.name = part
		copy.mesh = original.mesh
		copy.transform = original.transform
		add_child(copy)
		original.hide()
		if part == "Bottle":
			var plastic := ArtShapes.material(Color(0.89, 0.95, 0.90, 0.23), 0.0, 0.30)
			plastic.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			copy.material_override = plastic
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var liquid := ArtShapes.material(Color.WHITE, 0.0, 0.29)
	PALETTE.tint(liquid, station.station_id)
	_reservoir = ArtShapes.cylinder(self, "LiquidLevel", 0.116, 0.54, Vector3.ZERO, liquid, 20)
	var outlet: MeshInstance3D = get_node("Nozzle")
	outlet.material_override = ArtShapes.material(Color("#dfd8be"), 0.0, 0.44)
	_jet = ArtShapes.cylinder(self, "Stream", 0.015, 1.0, Vector3.ZERO, liquid, 9)
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jet.hide()
	update_amount(_capacity)


func update_amount(remaining: float) -> void:
	_capacity = maxf(_capacity, remaining)
	var portion: float = clampf(remaining / maxf(_capacity, 0.001), 0.0, 1.0)
	if is_equal_approx(portion, _previous_portion):
		return
	_previous_portion = portion
	_reservoir.scale.y = maxf(0.001, portion)
	_place_liquid(_jet.visible)
	_reservoir.visible = portion > 0.0


func dispense(landing: Vector3) -> void:
	var tip: Vector3 = landing + Vector3.UP * 0.27
	global_transform = Transform3D(POUR_BASIS, tip - POUR_BASIS * NOZZLE)
	_jet.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1, tip.distance_to(landing), 1)), tip.lerp(landing, 0.5))
	_place_liquid(true)
	_jet.show()


func reset() -> void:
	transform = _rest
	_place_liquid(false)
	_jet.hide()


func _place_liquid(tipped: bool) -> void:
	var half_level: float = 0.27 * _previous_portion
	_reservoir.position.y = 0.239 - half_level if tipped else -0.301 + half_level
