class_name ReportModel
extends RefCounted
const RULES: ReportRules = preload("res://data/balance/report_rules.tres")

static func ratings(data: Dictionary) -> Dictionary:
	var service: float = clampf(float(data.service_rating) if data.service_rating != null else 0.0, 0.0, 100.0)
	var earnings: float = clampf(data.profit / RULES.high_profit, 0.0, 1.0) * 100.0
	var expenses: float = clampf(data.breakdown.served / data.expenses, 0.0, 1.0) * 100.0 if data.expenses > 0.0 else 0.0
	return {&"Service": service, &"Earnings": earnings, &"Expenses": expenses,
		&"Overall": (service + earnings + expenses) / 3.0}


static func reactions(data: Dictionary) -> Dictionary:
	var money: String = "money_high" if data.profit >= RULES.high_profit else "money_medium" if data.profit >= 0.0 else "money_low"
	var service: String = "service_empty" if data.service_rating == null else "service_high" if data.service_rating >= RULES.high_service else "service_medium" if data.service_rating >= RULES.medium_service else "service_low"
	return {"money": RULES.lines[money], "service": RULES.lines[service]}

static func reason_counts(data: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for result: Dictionary in data.results:
		for reason: Dictionary in result.get("reasons", []):
			counts[reason.text] = counts.get(reason.text, 0) + 1
	return counts
