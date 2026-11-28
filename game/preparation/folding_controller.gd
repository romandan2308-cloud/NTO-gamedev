class_name FoldingController
extends Node

const STEP_LABELS: Array[String] = ["Загнуть левый край", "Загнуть правый край", "Загнуть нижний край", "Скрутить шаурму"]
const INSTRUCTIONS: String = "Нажмите кнопку следующего сгиба или подсвеченный край."

var _shift: ShiftController
var _edges: Dictionary[StringName, Array] = {}
var _selected_board: StringName = &""
var hint: String = INSTRUCTIONS


func configure(shift: ShiftController) -> void:
	_shift = shift
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.65, 0.14, 0.85)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for number: int in [1, 2]:
		var board: KitchenFocusArea = shift.get_node("World/Kitchen/Stations/Board%d" % number)
		var edges: Array[KitchenFocusArea] = []
		for id: StringName in OrderFulfillmentService.FOLD_EDGES:
			var edge := KitchenFocusArea.new()
			edge.name = "Fold_" + String(id)
			edge.station_id = StringName("fold:%s:%s" % [board.station_id, id])
			edge.collision_layer = 0
			edge.collision_mask = 0
			edge.monitoring = false
			edge.position = Vector3(-0.53 if id == &"left" else 0.53 if id == &"right" else 0.0, 0.128,
				0.29 if id == &"bottom" else -0.29 if id == &"roll" else 0.0)
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			var side: bool = id in [&"left", &"right"]
			shape.size = Vector3(0.24, 0.07, 0.66) if side else Vector3(0.70, 0.07, 0.19)
			collision.shape = shape
			edge.add_child(collision)
			var marker := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.16, 0.012, 0.58) if side else Vector3(0.60, 0.012, 0.12)
			marker.mesh = box
			marker.material_override = material
			marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			edge.add_child(marker)
			board.add_child(edge)
			edges.append(edge)
		_edges[board.station_id] = edges
	shift.interaction.world_pressed.connect(_pressed)
	shift.interaction.selection_changed.connect(_selection_changed)
	shift._camera_rig.view_changed.connect(func(_view: StringName) -> void: refresh())
	shift.session.pause_changed.connect(func(_paused: bool) -> void: refresh())
	shift.session.simulation_advanced.connect(func(_delta: float, _elapsed: float) -> void: refresh())
	refresh()


func begin(board_id: StringName = &"") -> void:
	hint = INSTRUCTIONS
	_selected_board = board_id
	_shift._camera_rig.select_view(KitchenCameraRig.OVERVIEW)
	_shift.interaction.select_tool(InteractionController.ToolMode.FOLD)


func can_fold(board_id: StringName, dish: Dictionary) -> bool:
	return _shift.interaction.tool_mode == InteractionController.ToolMode.FOLD \
		and (_selected_board.is_empty() or board_id == _selected_board) \
		and not dish.is_empty() and dish.readiness == DishModel.Readiness.ASSEMBLING \
		and dish.fold_step < STEP_LABELS.size() and _shift.orders.snapshot(dish.order_id).state == "active"


func next_step(board_id: StringName, pressed_edge: StringName = &"") -> void:
	var dish: Dictionary = _shift.preparation.model.draft(board_id)
	if not _shift.preparation._can_work() or not _shift.fulfillment.held_order.is_empty() or not can_fold(board_id, dish) or dish.fold_remaining > 0.0:
		return
	var expected: StringName = OrderFulfillmentService.FOLD_EDGES[dish.fold_step]
	if not pressed_edge.is_empty() and pressed_edge != expected:
		return
	hint = INSTRUCTIONS if _shift.fulfillment.fold_edge(dish.order_id, expected) else _shift.fulfillment.last_error
	_shift.preparation.sync_views()
	refresh()


func unfold(board_id: StringName) -> void:
	if not _shift.preparation._can_work() or not _shift.fulfillment.held_order.is_empty():
		return
	var dish: Dictionary = _shift.preparation.model.draft(board_id)
	if dish.is_empty() or not _shift.fulfillment.unfold(dish.order_id):
		return
	_shift.preparation.show_message("Лаваш развёрнут. Можно продолжить сборку.")
	_shift.preparation.sync_views()
	refresh()


func refresh() -> void:
	var available: bool = _shift._camera_rig.current_view == KitchenCameraRig.OVERVIEW and _shift.preparation._can_work() and _shift.fulfillment.held_order.is_empty()
	for board_id: StringName in _edges:
		var dish: Dictionary = _shift.preparation.model.draft(board_id)
		var active: int = dish.fold_step if available and can_fold(board_id, dish) and dish.fold_remaining == 0.0 else -1
		var edges: Array = _edges[board_id]
		for index: int in range(edges.size()):
			var edge: KitchenFocusArea = edges[index]
			edge.visible = index == active
			edge.collision_layer = 2 if index == active else 0


func _selection_changed() -> void:
	if _shift.interaction.tool_mode != InteractionController.ToolMode.FOLD:
		_selected_board = &""
	refresh()


func _pressed(target: KitchenFocusArea, _point: Vector3) -> void:
	if String(target.station_id).begins_with("fold:"):
		var board: KitchenFocusArea = target.get_parent()
		next_step(board.station_id, StringName(String(target.name).trim_prefix("Fold_")))
	elif _edges.has(target.station_id) and _shift.preparation._can_work():
		var dish: Dictionary = _shift.preparation.model.draft(target.station_id)
		if can_fold(target.station_id, dish):
			hint = "Дождитесь завершения сгиба." if dish.fold_remaining > 0.0 else "Следующий шаг: %s." % STEP_LABELS[dish.fold_step].to_lower()
			_shift.preparation.refresh()
