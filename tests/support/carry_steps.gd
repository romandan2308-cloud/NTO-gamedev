extends RefCounted


static func move(flow: OrderFulfillmentService, id: StringName, slot: StringName) -> bool:
	# Реальные отдельные команды. При отказе drop предмет остаётся в руках.
	return flow.pickup(id) and flow.drop(slot)
