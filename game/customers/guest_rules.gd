class_name GuestRules
extends Resource

@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#9-очередь-и-постоянные-гости"
@export var profiles: Dictionary = {
	&"normal": {"name": "Гость", "position": 0, "patience": 120.0, "line": "Добрый вечер!"},
	&"courier": {"name": "Курьер", "position": 2, "patience": 90.0, "line": "Я на доставке, пожалуйста, побыстрее."},
	&"neighbour": {"name": "Соседка", "position": 5, "patience": 120.0, "line": "Мне, пожалуйста, точно по составу."},
	&"crispy": {"name": "Любитель хрустящего", "position": 8, "patience": 120.0, "line": "Люблю хрустящую и горячую."}
}
