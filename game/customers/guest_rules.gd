class_name GuestRules
extends Resource

@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#9-очередь-и-постоянные-гости"
@export var profiles: Dictionary = {
	&"normal": {"name": "Гость", "position": 0, "patience": 120.0, "line": "Добрый вечер!", "color": Color(0.55, 0.6, 0.65)},
	&"courier": {"name": "Курьер", "position": 2, "patience": 90.0, "line": "Я на доставке, пожалуйста, побыстрее.", "color": Color(0.2, 0.45, 0.9)},
	&"neighbour": {"name": "Соседка", "position": 5, "patience": 120.0, "line": "Мне, пожалуйста, точно по составу.", "color": Color(0.65, 0.3, 0.7)},
	&"crispy": {"name": "Любитель хрустящего", "position": 8, "patience": 120.0, "line": "Люблю хрустящую и горячую.", "color": Color(0.9, 0.45, 0.15)}
}
