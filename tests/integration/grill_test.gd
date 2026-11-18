extends SceneTree

const Fold = preload("res://tests/support/folding_steps.gd")
const Move = preload("res://tests/support/carry_steps.gd")
var _checks: int = 0
var _errors: int = 0

class Kitchen extends RefCounted:
	var orders := OrderService.new()
	var money := EconomyService.new()
	var prep: PreparationService
	var flow: OrderFulfillmentService
	func _init() -> void:
		var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
		var inventory: InventoryService = InventoryService.create(catalog, money).inventory
		prep = PreparationService.new(orders, inventory, catalog)
		flow = OrderFulfillmentService.new(orders, prep, money, catalog)
		for index: int in [1, 2]:
			var id := StringName(str(index))
			var board := StringName("board_%d" % index)
			orders.create_order(id, catalog, &"medium", [&"plain_lavash"], &"normal" if index == 1 else &"crispy")
			orders.bind_board(id, board)
			prep.place_lavash(board, &"plain_lavash")
			Fold.complete(flow, id)


func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var k := Kitchen.new()
	var events: Array[StringName] = []
	k.flow.grill_ready.connect(func(id: StringName) -> void: events.append(id))
	check(Move.move(k.flow, &"1", &"grill_1") and Move.move(k.flow, &"2", &"grill_2"), "Два места недоступны")
	check(not k.flow.set_grill_mode(&"grill_1", &"crispy"), "Режим занятого места изменён")
	k.flow.advance(20.0, k.flow.elapsed + 20.0)
	check(is_equal_approx(k.flow.dish(&"1").heat, 20.0) and k.flow.dish(&"1").reached_target, "Обычный режим не готов за 20 с")
	check(is_equal_approx(k.flow.dish(&"2").heat, 80.0 / 3.0) and not k.flow.dish(&"2").reached_target, "Места не независимы")
	k.flow.pickup(&"1")
	k.flow.advance(10.0, k.flow.elapsed + 10.0)
	check(is_equal_approx(k.flow.dish(&"2").heat, 40.0) and k.flow.dish(&"2").reached_target, "Хрустящая не готова за 30 с")
	check(events == [&"1", &"2"], "Сигнал готовности не однократный")
	check(k.flow.set_grill_mode(&"grill_1", &"crispy") and not k.flow.drop(&"grill_1"), "Готовое блюдо вернулось на гриль")
	var cross := Kitchen.new()
	cross.flow.set_grill_mode(&"grill_1", &"crispy")
	cross.flow.set_grill_mode(&"grill_2", &"normal")
	Move.move(cross.flow, &"1", &"grill_1")
	Move.move(cross.flow, &"2", &"grill_2")
	cross.flow.advance(15.0, cross.flow.elapsed + 15.0)
	check(cross.flow.dish(&"1").reached_target and is_equal_approx(cross.flow.dish(&"1").heat, 20.0), "Перекрёстное время 15 с неверно")
	Move.move(cross.flow, &"2", &"delivery_2")
	var partial: float = cross.flow.dish(&"2").heat
	cross.flow.advance(3.0, cross.flow.elapsed + 3.0)
	check(cross.flow.dish(&"2").heat == partial, "Снятое блюдо продолжило греться")
	Move.move(cross.flow, &"2", &"grill_2")
	cross.flow.advance(25.0, cross.flow.elapsed + 25.0)
	check(cross.flow.dish(&"2").reached_target and cross.flow.dish(&"2").heat == 40.0, "Возврат потерял H или время 40 с")
	check(not cross.flow.set_grill_mode(&"missing", &"normal") and not cross.flow.set_grill_mode(&"grill_1", &"invalid"), "Неверные режимы приняты")
	check(cross.money.revenue == 0.0 and cross.money.expenses == 16.0, "Нагрев/перенос повторно списали деньги")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.get_node("World/Kitchen/CameraRig").select_view(&"grill")
	await process_frame
	var choice: OptionButton = shift.get_node("Overlay/GrillStatus").find_child("Mode1", true, false)
	choice.select(1)
	choice.item_selected.emit(1)
	check(shift.fulfillment.grill_mode(&"grill_1") == &"crispy" and (shift.get_node("Overlay/GrillStatus") as Control).visible, "UI не переключает режим")
	shift.get_node("World/Kitchen/CameraRig").select_view(&"overview")
	check(not (shift.get_node("Overlay/GrillStatus") as Control).visible, "Полоски гриля видны в общем виде")
	if _errors == 0:
		print("PASS: два гриля и накопленный нагрев (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _errors == 0 else 1)

func check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_errors += 1
		push_error(message)
