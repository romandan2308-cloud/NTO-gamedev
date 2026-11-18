extends SceneTree

const First = preload("res://tests/integration/first_order_test.gd")
const Fold = preload("res://tests/support/folding_steps.gd")
const Move = preload("res://tests/support/carry_steps.gd")
var checks: int = 0
var errors: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var f := First.Fixture.new(catalog)
	var position := Vector3(0, 1.03, 0)
	check(f.preparation.spill(&"spill", &"chicken", position, 0.3) > 0.0, "Нет фактического загрязнения")
	check(is_equal_approx(f.economy.expenses, 3.5), "Рассыпание не оплачено пропорционально")
	var snapshot: Dictionary = f.preparation.dirt.snapshot()
	snapshot.clear()
	check(f.preparation.dirt.has_residue and f.preparation.dirt.snapshot().size() == 1, "Снимок изменил поверхность")
	check(f.preparation.spill(&"spill", &"chicken", position, 0.3) == 0.0 and is_equal_approx(f.economy.expenses, 3.5), "Повтор загрязнения повторно оплачен")
	check(f.preparation.spill(&"other", &"basic_sauce", Vector3(1, 1.03, 0), 2.0) > 0.0, "Нельзя пролить продукт, пока есть другая лужа")
	check(f.preparation.place_lavash(&"board_1", &"plain_lavash"), "Лужи заблокировали первую доску")
	check(f.orders.create_order(&"2", catalog, &"medium", First.IDS) and f.orders.bind_board(&"2", &"board_2") and f.preparation.place_lavash(&"board_2", &"plain_lavash"), "Лужи заблокировали вторую доску")
	check(f.preparation.dirt.collect(position, 5.0) > 0.0 and f.preparation.dirt.held_amount > 0.0, "Лопатка не собрала часть остатков")
	check(f.preparation.apply_meat(&"apply", &"board_1", Vector2(0.5, 0.5), 0.3) > 0.0, "Лужи или заполненная лопатка заблокировали нанесение")
	check(f.preparation.move_filling(&"board_1", Vector2(0.5, 0.5), Vector2(0.65, 0.5), 5.0) > 0.0, "Лужи заблокировали правку начинки")
	check(f.flow.pickup(&"1") and f.flow.drop(&"board_1"), "Лужи заблокировали перенос несвёрнутого блюда")
	check(Fold.complete(f.flow, &"1") and f.flow.unfold(&"1") and Fold.complete(f.flow, &"1"), "Лужи заблокировали сгибы или разворот")
	check(Move.move(f.flow, &"1", &"grill_1"), "Лужи заблокировали перенос свёрнутого блюда")
	f.tick(20.0)
	check(f.flow.dish(&"1").reached_target, "Лужи остановили гриль")
	var expenses: float = f.economy.expenses
	check(Move.move(f.flow, &"1", &"delivery_1") and f.flow.serve(&"1"), "Лужи заблокировали выдачу")
	check(is_equal_approx(f.economy.expenses, expenses) and f.preparation.dirt.has_residue, "Выдача повторно списала продукты или удалила остатки")
	if errors == 0:
		print("PASS: остатки не блокируют сборку (%d проверок)" % checks)
	await AudioTestCleanup.finish(self, 0 if errors == 0 else 1)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(message)
