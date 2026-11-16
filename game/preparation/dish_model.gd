class_name DishModel
extends RefCounted

enum Readiness { ASSEMBLING, FOLDED, COOKED, BURNT }
const GEOMETRY: DraftGeometryRules = preload("res://data/balance/draft_geometry.tres")

var id: StringName
var order_id: StringName
var origin_board: StringName
var location_id: StringName
var lavash_id: StringName
var meat_amount: float = 0.0
var target_amount: float
var cells := PackedFloat64Array()
var occupied_cells: int = 0
var readiness: Readiness = Readiness.ASSEMBLING
var heat_seconds: float = 0.0
var required_heat_seconds: float
var seconds_after_ready: float = 0.0
var seconds_since_removed: float = 0.0
var reached_target: bool = false
var untidy_fold: bool = false
var waste_amount: float = 0.0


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
	# Утверждённые подходящие времена §6. Упрощённый гриль T11;
	# реальные режимы и H подключаются в T17, не определяются этой моделью.
	required_heat_seconds = 30.0 if order.roast == &"crispy" else 20.0


func actual_amounts() -> Dictionary[StringName, float]:
	var amounts: Dictionary[StringName, float] = {lavash_id: 1.0}
	if meat_amount > 0.0:
		amounts[PreparationService.MEAT_ID] = meat_amount
	return amounts


func snapshot() -> Dictionary:
	return {"id": id, "order_id": order_id, "origin_board": origin_board,
		"location_id": location_id, "lavash_id": lavash_id, "meat_amount": meat_amount,
		"target_amount": target_amount, "cells": cells.duplicate(), "occupied_cells": occupied_cells,
		"readiness": readiness, "heat_seconds": heat_seconds, "required_heat_seconds": required_heat_seconds,
		"seconds_after_ready": seconds_after_ready, "seconds_since_removed": seconds_since_removed,
		"actual": actual_amounts(), "geometry": geometry(), "untidy_fold": untidy_fold, "waste_amount": waste_amount}
