class_name DishModel
extends RefCounted

enum Readiness { ASSEMBLING, FOLDED, COOKED, BURNT }
const GEOMETRY: DraftGeometryRules = preload("res://data/balance/draft_geometry.tres")
const SAUCE_STAMP_SPACING: float = 0.028

var id: StringName
var order_id: StringName
var origin_board: StringName
var location_id: StringName
var lavash_id: StringName
var meat_amount: float = 0.0
var target_amount: float
var cells := PackedFloat64Array()
var layers: Dictionary[StringName, PackedFloat64Array] = {}
var categories: Dictionary[StringName, StringName] = {}
var waste_by_ingredient: Dictionary[StringName, float] = {}
var occupied_cells: int = 0
var readiness: Readiness = Readiness.ASSEMBLING
var heat_seconds: float = 0.0
var heat: float = 0.0
var heat_target: float = 20.0
var seconds_after_ready: float = 0.0
var seconds_since_removed: float = 0.0
var reached_target: bool = false
var cooling_started: bool = false
var untidy_fold: bool = false
var fold_step: int = 0
var fold_remaining: float = 0.0
var impact_bend: Vector2 = Vector2.ZERO
var falls: int = 0
var fall_sequence: int = 0
var counted_fall_sequence: int = 0
var floor_position: Vector3 = Vector3.ZERO
var waste_amount: float = 0.0
var paid_cost: float = 0.0
var waste_cost: float = 0.0
var _cost_layers: Dictionary[StringName, PackedFloat64Array] = {}
var _sauce_positions: Dictionary[StringName, PackedVector2Array] = {}


func geometry() -> Dictionary:
	var total: float = 0.0
	var edge: float = 0.0
	var height: float = 0.0
	for cell: int in range(cells.size()):
		var amount: float = cells[cell]
		total += amount
		height = maxf(height, amount * GEOMETRY.height_per_unit)
		var x: float = (float(cell % PreparationService.COLUMNS) + 0.5) / PreparationService.COLUMNS
		if x < GEOMETRY.edge_band or x > 1.0 - GEOMETRY.edge_band:
			edge += amount
	var fraction: float = edge / total if total > 0.0 else 0.0
	return {"max_height": height, "edge_fraction": fraction,
		"untidy": height > GEOMETRY.max_height + 1e-12 or fraction > GEOMETRY.edge_volume_limit + 1e-12}


func _init(dish_id: StringName, order: Dictionary, board_id: StringName, lavash: StringName, target: float) -> void:
	id = dish_id
	order_id = order.id
	origin_board = board_id
	location_id = board_id
	lavash_id = lavash
	target_amount = target
	cells.resize(PreparationService.COLUMNS * PreparationService.ROWS)
	# Цель блюда из чека; скорость накопления H задаёт режим занятого гриля.
	heat_target = 40.0 if order.roast == &"crispy" else 20.0


func actual_amounts() -> Dictionary[StringName, float]:
	var amounts: Dictionary[StringName, float] = {lavash_id: 1.0}
	for ingredient: StringName in layers:
		var total: float = 0.0
		for amount: float in layers[ingredient]:
			total += amount
		if total > 0.0:
			amounts[ingredient] = total
	return amounts


func add_amount(ingredient: StringName, category: StringName, cell: int, amount: float, expense: float = 0.0) -> void:
	if not layers.has(ingredient):
		var layer := PackedFloat64Array()
		layer.resize(cells.size())
		layers[ingredient] = layer
		_cost_layers[ingredient] = layer.duplicate()
		categories[ingredient] = category
	var layer: PackedFloat64Array = layers[ingredient]
	var costs: PackedFloat64Array = _cost_layers[ingredient]
	costs[cell] += expense
	_cost_layers[ingredient] = costs
	paid_cost += expense
	layer[cell] += amount
	layers[ingredient] = layer
	if category != &"sauce":
		if cells[cell] == 0.0:
			occupied_cells += 1
		cells[cell] += amount
	if category == &"meat":
		meat_amount += amount


func record_sauce_position(ingredient: StringName, position: Vector2, start_stroke: bool) -> void:
	var positions: PackedVector2Array = _sauce_positions.get(ingredient, PackedVector2Array())
	if not positions.is_empty() and not start_stroke:
		var distance: Vector2 = (positions[-1] - position) * PreparationService.LAVASH_SIZE
		if distance.length_squared() < SAUCE_STAMP_SPACING * SAUCE_STAMP_SPACING:
			return
	if not positions.has(position):
		positions.append(position)
		_sauce_positions[ingredient] = positions


func edit_solid(from: int, to: int, amount: float, remove: bool) -> float:
	var total: float = cells[from]
	var moved: float = minf(amount, total)
	if moved <= 0.0:
		return 0.0
	for ingredient: StringName in layers:
		if categories[ingredient] == &"sauce":
			continue
		var layer: PackedFloat64Array = layers[ingredient]
		# Полный перенос/удаление обнуляет слой точно, без призрачных ID
		# из-за остатка порядка машинной погрешности.
		var part: float = layer[from] if moved == total else moved * (layer[from] / total)
		var costs: PackedFloat64Array = _cost_layers[ingredient]
		var moved_cost: float = costs[from] if part == layer[from] else costs[from] * part / layer[from] if layer[from] > 0.0 else 0.0
		costs[from] = maxf(0.0, costs[from] - moved_cost)
		if remove: waste_cost += moved_cost
		else: costs[to] += moved_cost
		_cost_layers[ingredient] = costs
		layer[from] = maxf(0.0, layer[from] - part)
		if remove:
			waste_by_ingredient[ingredient] = waste_by_ingredient.get(ingredient, 0.0) + part
			if categories[ingredient] == &"meat":
				meat_amount = maxf(0.0, meat_amount - part)
		else:
			layer[to] += part
		layers[ingredient] = layer
	cells[from] = maxf(0.0, cells[from] - moved)
	if remove:
		waste_amount += moved
	else:
		cells[to] += moved
	occupied_cells = 0
	for mass: float in cells:
		if mass > 0.0:
			occupied_cells += 1
	return moved


func shake_solids(fraction: float, direction: Vector2) -> Dictionary:
	var before: Dictionary = waste_by_ingredient.duplicate()
	for index: int in cells.size():
		var uv := Vector2(float(index % PreparationService.COLUMNS) / (PreparationService.COLUMNS - 1),
			floorf(float(index) / PreparationService.COLUMNS) / (PreparationService.ROWS - 1))
		# Loose filling at the trailing edge falls first.
		var exposure: float = clampf(0.62 + (uv - Vector2(0.5, 0.5)).dot(direction) * 0.8, 0.2, 1.0)
		var lost: float = cells[index] * fraction * exposure
		if cells[index] < 0.21 and lost > 0.0:
			lost = cells[index]
		if lost > 0.0:
			edit_solid(index, index, lost, true)
	var scattered: Dictionary = {}
	for ingredient: StringName in waste_by_ingredient:
		var amount: float = waste_by_ingredient[ingredient] - before.get(ingredient, 0.0)
		if amount > 0.0:
			scattered[ingredient] = amount
	return scattered


func land_open_sheet(edge: Vector2, speed: float) -> Dictionary:
	if readiness != Readiness.ASSEMBLING or speed < 0.8:
		return {}
	var direction: Vector2 = edge.normalized()
	var exposure: float = 1.0 - float(fold_step) * 0.18
	var strength: float = clampf(speed / 4.0, 0.25, 1.0)
	if not direction.is_zero_approx():
		impact_bend = direction * strength * exposure
	return shake_solids(0.8 * strength * exposure, direction)


func can_unfold() -> bool:
	return location_id in [&"board_1", &"board_2"] and heat_seconds == 0.0 \
		and (fold_step > 0 or fold_remaining > 0.0 or not impact_bend.is_zero_approx())


func sauce_coverage(ingredient: StringName) -> float:
	if not layers.has(ingredient) or categories[ingredient] != &"sauce":
		return 0.0
	var covered: int = 0
	var count: int = 0
	for row: int in range(1, PreparationService.ROWS - 1):
		for column: int in range(1, PreparationService.COLUMNS - 1):
			count += 1
			if layers[ingredient][row * PreparationService.COLUMNS + column] >= GEOMETRY.sauce_visible_minimum:
				covered += 1
	return float(covered) / count


func _layer_snapshots() -> Dictionary:
	var copy: Dictionary = {}
	for ingredient: StringName in layers:
		copy[ingredient] = layers[ingredient].duplicate()
	return copy


func _coverage_snapshots() -> Dictionary:
	var copy: Dictionary = {}
	for ingredient: StringName in layers:
		if categories[ingredient] == &"sauce":
			copy[ingredient] = sauce_coverage(ingredient)
	return copy


func snapshot() -> Dictionary:
	return {"id": id, "order_id": order_id, "origin_board": origin_board,
		"location_id": location_id, "lavash_id": lavash_id, "meat_amount": meat_amount,
		"target_amount": target_amount, "cells": cells.duplicate(), "occupied_cells": occupied_cells,
		"readiness": readiness, "heat": heat, "heat_target": heat_target, "reached_target": reached_target, "heat_seconds": heat_seconds,
		"cooling_started": cooling_started, "seconds_after_ready": seconds_after_ready, "seconds_since_removed": seconds_since_removed,
		"actual": actual_amounts(), "layers": _layer_snapshots(), "categories": categories.duplicate(),
		"sauce_coverage": _coverage_snapshots(), "sauce_positions": _sauce_positions.duplicate(true),
		"waste_by_ingredient": waste_by_ingredient.duplicate(),
		"fold_step": fold_step, "fold_remaining": fold_remaining, "impact_bend": impact_bend, "can_unfold": can_unfold(), "falls": falls,
		"fall_sequence": fall_sequence, "floor_position": floor_position,
		"geometry": geometry(), "untidy_fold": untidy_fold, "waste_amount": waste_amount, "paid_cost": paid_cost, "waste_cost": waste_cost}
