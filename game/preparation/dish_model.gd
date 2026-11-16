class_name DishModel
extends RefCounted

enum Readiness { ASSEMBLING, FOLDED, COOKED, BURNT }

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
		"actual": actual_amounts()}
