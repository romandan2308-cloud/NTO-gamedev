class_name PhoneRules
extends Resource
@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#12-сценарий-самостоятельной-смены"
@export var trigger_seconds: float = 300.0
@export var trigger_orders: int = 3
@export var auto_answer_seconds: float = 15.0
@export var dialogue_seconds: float = 8.0
@export var supplier_line: String = "Поставщик: Машина задержалась, до вашего закрытия не успеем. Сегодня придётся работать с тем, что осталось. Извините."
