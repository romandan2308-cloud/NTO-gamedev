class_name ReportRules
extends Resource
@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#13-отчёт-и-финальные-реплики"
@export var high_profit: float = 2500.0
@export var medium_service: float = 40.0
@export var high_service: float = 70.0
@export var lines: Dictionary = {
	"money_high": "Касса сегодня поработала. Теперь посмотрим, что скажут гости.",
	"money_medium": "Смена без убытка. Есть куда расти, особенно если меньше отправлять в ведро.",
	"money_low": "Продукты обошлись дороже заказов. В следующий раз разберём, где ушёл запас.",
	"service_high": "Гости довольны. У этой стойки появился ещё один человек, которому доверяют.",
	"service_medium": "Кому-то всё понравилось, кому-то пришлось ждать. Посмотри причины.",
	"service_low": "С отзывами сегодня тяжело. Заработок отдельно, доверие гостей отдельно.",
	"service_empty": "Недостаточно данных о гостях."
}
