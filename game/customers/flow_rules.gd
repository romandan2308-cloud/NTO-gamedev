class_name FlowRules
extends Resource

@export var status: String = "provisional"
@export var source: String = "docs/game_design.md#9-очередь-и-постоянные-гости"
@export var capacity: int = 2
@export var approach_seconds: float = 6.5
@export var base_interval: float = 50.0
@export var patience: float = 120.0
@export var middle_interval: float = 40.0
@export var fast_interval: float = 30.0
@export var middle_successes: int = 2
@export var fast_successes: int = 5
@export var success_score: float = 70.0
@export var close_after: float = 540.0
