class_name FoldingController
extends Node

var _shift: ShiftController
var _edges: Array[KitchenFocusArea] = []


func configure(shift: ShiftController) -> void:
	_shift = shift
	for number: int in [1, 2]:
		var board: Node3D = shift.get_node("World/Kitchen/Stations/Board%d" % number)
		for id: StringName in OrderFulfillmentService.FOLD_EDGES:
			var edge := KitchenFocusArea.new()
			edge.name = "Fold_" + String(id)
			edge.station_id = StringName("fold:board_%d:%s" % [number, id])
			edge.view_id = &"preparation"
			edge.collision_layer = 0
			edge.collision_mask = 0
			edge.monitoring = false
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.14, 0.08, 0.65) if id in [&"left", &"right"] else Vector3(0.85, 0.08, 0.13)
			collision.shape = shape
			edge.add_child(collision)
			edge.position = Vector3(-0.56 if id == &"left" else 0.56 if id == &"right" else 0.0, 0.13, 0.30 if id == &"bottom" else -0.30 if id == &"roll" else 0.0)
			var marker := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(shape.size.x, 0.012, shape.size.z)
			marker.mesh = box
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(1.0, 0.55, 0.08, 0.8)
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			marker.material_override = material
			edge.add_child(marker)
			var label := Label3D.new()
			label.name = "StepLabel"
			label.text = "%d · %s" % [OrderFulfillmentService.FOLD_EDGES.find(id) + 1, {&"left": "Левый", &"right": "Правый", &"bottom": "Нижний", &"roll": "Скрутить"}[id]]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.position.y = 0.18
			label.font_size = 44
			label.pixel_size = 0.005
			label.modulate = Color(1.0, 0.85, 0.3)
			edge.add_child(label)
			board.add_child(edge)
			_edges.append(edge)
	shift.interaction.world_pressed.connect(_pressed)
	shift.interaction.selection_changed.connect(refresh)
	shift.session.simulation_advanced.connect(func(_delta: float, _elapsed: float) -> void: refresh())
	refresh()


func refresh() -> void:
	for edge: KitchenFocusArea in _edges:
		var board_id := StringName(String(edge.station_id).split(":")[1])
		var dish: Dictionary = _shift.preparation.model.draft(board_id)
		var enabled: bool = _shift.interaction.tool_mode == InteractionController.ToolMode.FOLD and not dish.is_empty() and dish.readiness == DishModel.Readiness.ASSEMBLING
		edge.visible = enabled
		var step: int = OrderFulfillmentService.FOLD_EDGES.find(StringName(String(edge.station_id).split(":")[2]))
		var current: bool = enabled and dish.fold_step == step and dish.fold_remaining == 0.0
		for child: Node in edge.get_children():
			if child is MeshInstance3D or child is Label3D:
				child.visible = current
		edge.collision_layer = 2 if enabled else 0


func _pressed(edge: KitchenFocusArea, _point: Vector3) -> void:
	if _shift.interaction.tool_mode != InteractionController.ToolMode.FOLD or not String(edge.station_id).begins_with("fold:") or not _shift.preparation._can_work():
		return
	var parts: PackedStringArray = String(edge.station_id).split(":")
	var order_id: StringName = _shift.orders.board_order(StringName(parts[1]))
	if not _shift.fulfillment.fold_edge(order_id, StringName(parts[2])):
		_shift.preparation.show_message(_shift.fulfillment.last_error)
	else:
		_shift.preparation.show_message("Сгиб выполняется…")
	_shift.preparation.sync_views()
