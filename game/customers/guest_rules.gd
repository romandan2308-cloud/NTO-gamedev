class_name GuestRules
extends Resource

@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#9-очередь-и-постоянные-гости"
@export var profiles: Dictionary = {
	&"normal": {"name": "Гость", "position": 0, "patience": 120.0, "line": "Добрый вечер!", "color": Color("#313342")},
	&"courier": {"name": "Курьер", "position": 2, "patience": 90.0, "line": "Я на доставке, пожалуйста, побыстрее.", "color": Color("#834439")},
	&"neighbour": {"name": "Соседка", "position": 5, "patience": 120.0, "line": "Мне, пожалуйста, точно по составу.", "color": Color("#633746")},
	&"crispy": {"name": "Любитель хрустящего", "position": 8, "patience": 120.0, "line": "Люблю хрустящую и горячую.", "color": Color("#4d594c")}
}
