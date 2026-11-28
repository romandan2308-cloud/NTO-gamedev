extends RefCounted


static func move(flow: OrderFulfillmentService, id: StringName, slot: StringName) -> bool:
	return flow.pickup(id) and flow.drop(slot)
