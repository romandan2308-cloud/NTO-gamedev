extends RefCounted


# Только сценарный драйвер: проходит настоящие команды и время каждой
# анимации; игрового сокращённого API мгновенного сгиба нет.
static func complete(flow: OrderFulfillmentService, id: StringName) -> bool:
	for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
		if not flow.fold_edge(id, edge):
			return false
		flow.advance(DishModel.GEOMETRY.fold_seconds, flow.elapsed + DishModel.GEOMETRY.fold_seconds)
	return flow.dish(id).readiness == DishModel.Readiness.FOLDED
