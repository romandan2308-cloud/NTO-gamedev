class_name RecyclingService
extends RefCounted

const MAX_CHARGES: int = 3
var _charges: int = MAX_CHARGES
var _portion: float
var _inventory: InventoryService
var _dirt: SurfaceDirt
var last_error: String = ""

var charges: int:
	get:
		return _charges

var portion: float:
	get:
		return _portion


func _init(dirt: SurfaceDirt, inventory: InventoryService, catalog: GameDataCatalog) -> void:
	_dirt = dirt
	_inventory = inventory
	_portion = catalog.balance.recovered_meat_amount.value


func recycle() -> bool:
	last_error = ""
	if _charges == 0:
		return _reject("Заряды переработки закончились. Платная начинка доступна; остатки можно выбросить.")
	var pile: int = _dirt.recyclable_pile()
	if pile < 0:
		return _reject("Соберите всю кучку. Частично выброшенные остатки отправьте в мусор.")
	var result: EconomyService.Result = _inventory.restore_recovered(StringName("recycle:surface:%d" % pile), _portion)
	if result.status != EconomyService.Status.APPLIED:
		return _reject(result.error if not result.error.is_empty() else "Кучка уже переработана")
	# Синхронная команда: после успешной записи состояние кучки ещё то же.
	var closed: bool = _dirt.finish_recycling(pile)
	assert(closed)
	_charges -= 1
	return true


func _reject(message: String) -> bool:
	last_error = message
	return false
