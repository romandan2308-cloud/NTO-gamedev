extends SceneTree

const First = preload("res://tests/integration/first_order_test.gd")
const Fold = preload("res://tests/support/folding_steps.gd")
const Move = preload("res://tests/support/carry_steps.gd")
var checks: int = 0
var errors: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var f := First.Fixture.new(GameDataCatalog.load_checked().catalog)
	f.prepare()
	check(Fold.complete(f.flow, &"1"), "Не подготовлено свёрнутое блюдо")
	var expenses: float = f.economy.expenses
	check(f.preparation.spill(&"spill", &"chicken", Vector3(0, 1.04, 0), 0.3) > 0.0, "Нет фактического загрязнения")
	check(is_equal_approx(f.economy.expenses - expenses, 3.5), "Рассыпание не оплачено пропорционально")
	check(f.preparation.dirt.blocked and f.preparation.dirt.snapshot().size() == 1, "Нет загрязнённой поверхности")
	var snapshot: Dictionary = f.preparation.dirt.snapshot()
	snapshot.clear()
	check(f.preparation.dirt.blocked, "Снимок изменил поверхность")
	expenses = f.economy.expenses
	check(f.preparation.spill(&"spill", &"chicken", Vector3.ZERO, 0.3) == 0.0 and f.economy.expenses == expenses, "Повтор загрязнения повторно оплачен")
	check(not f.preparation.place_lavash(&"board_2", &"plain_lavash") and f.preparation.last_error == "Сначала уберите стол", "Вторая доска не заблокирована")
	check(f.preparation.apply_meat(&"blocked", &"board_1", Vector2.ONE * 0.5, 1.0) == 0.0, "Нанесение не заблокировано")
	check(f.preparation.move_filling(&"board_1", Vector2.ZERO, Vector2.ONE * 0.5, 1.0) == 0.0 and not f.flow.unfold(&"1"), "Исправление/разворот доступны")
	check(Move.move(f.flow, &"1", &"grill_1"), "Грязь заблокировала перенос свёрнутого")
	f.tick(20.0)
	check(f.flow.dish(&"1").reached_target, "Грязь остановила гриль")
	check(Move.move(f.flow, &"1", &"delivery_1") and f.flow.serve(&"1"), "Грязь заблокировала выдачу")
	check(f.economy.expenses == expenses, "Блокировка повторно списала продукты")
	check(not f.flow.fold_edge(&"1", &"left"), "Грязь не блокирует сгибы")
	if errors == 0:
		print("PASS: загрязнение и общая блокировка (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if errors == 0 else 1)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(message)
