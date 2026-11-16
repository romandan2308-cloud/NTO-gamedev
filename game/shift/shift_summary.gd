class_name ShiftSummary
extends RefCounted
var _data: Dictionary = {}

func capture(orders: OrderService, economy: EconomyService, flow: OrderFulfillmentService, preparation: PreparationService) -> bool:
	if not _data.is_empty(): return false
	var served: Array[Dictionary] = []
	var cancelled: Array[Dictionary] = []
	var unfinished: Array[Dictionary] = []
	var results: Array[Dictionary] = []
	var total_rating: float = 0.0
	var successful: int = 0
	var served_cost: float = 0.0
	var waste: float = preparation.spill_cost + flow.removed_cost
	var spoiled: float = flow.spoiled_cost
	var uncompleted_cost: float = 0.0
	for order: Dictionary in orders.snapshots():
		if order.state == "served":
			served.append(order)
			total_rating += order.rating
			var result: Dictionary = flow.result(order.id)
			results.append(result)
			if order.rating >= 70: successful += 1
			waste += result.get("waste_cost", 0.0)
			served_cost += result.get("paid_cost", 0.0) - result.get("waste_cost", 0.0)
		elif order.state == "cancelled": cancelled.append(order)
		else: unfinished.append(order)
	for dish: Dictionary in flow.all_dishes():
		waste += dish.waste_cost
		if dish.readiness == DishModel.Readiness.BURNT: spoiled += dish.paid_cost - dish.waste_cost
		else: uncompleted_cost += dish.paid_cost - dish.waste_cost
	var completed: int = served.size() + cancelled.size()
	var count: int = completed + unfinished.size()
	_data = {"served": served, "cancelled": cancelled, "unfinished": unfinished,
		"successful": successful, "results": results, "rating_sum": total_rating,
		"mean_rating": total_rating / completed if completed > 0 else null,
		"service_rating": total_rating / count if count > 0 else null,
		"revenue": economy.revenue, "expenses": economy.expenses, "profit": economy.profit,
		"journal": economy.entries(), "dishes": flow.all_dishes(),
		"breakdown": {"served": served_cost, "waste": waste, "spoiled": spoiled,
			"discarded": flow.discarded_cost, "unfinished": uncompleted_cost,
			"other": maxf(0.0, economy.expenses - served_cost - waste - spoiled - flow.discarded_cost - uncompleted_cost)},
		"recycled": RecyclingService.MAX_CHARGES - preparation.recycling.charges,
		"recovered_portions": RecyclingService.MAX_CHARGES - preparation.recycling.charges,
		"recovered_amount": (RecyclingService.MAX_CHARGES - preparation.recycling.charges) * preparation.recycling.portion}
	flow.close()
	preparation.close()
	economy.close()
	orders.close()
	return true

func snapshot() -> Dictionary:
	return _data.duplicate(true)
