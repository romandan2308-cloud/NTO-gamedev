extends "res://tests/integration/menu_generation_test.gd"
const Folding = preload("res://tests/support/folding_steps.gd")

func run() -> void:
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var orders := OrderService.new()
	var inventory: InventoryService = InventoryService.create(catalog, EconomyService.new()).inventory
	var generator := OrderGenerator.new(catalog, orders, inventory, 123)
	var queue := QueueService.new(orders, generator)
	queue.start()
	var walk: float = queue.rules.approach_seconds
	expect(queue.active().is_empty() and queue.approaching().progress == 0.0, "Первый заказ появился до подхода")
	queue.advance(walk)
	expect(queue.active().size() == 1 and orders.snapshot(&"1").arrived_at == walk, "Первый гость не заказал у стойки")
	queue.advance(200.0)
	expect(queue.active().size() == 2 and orders.snapshots().size() == 2, "В очереди скрытый третий заказ")
	var before: Dictionary = orders.snapshot(&"1")
	orders.cancel(&"2")
	queue.advance(200.0)
	expect(queue.active().size() == 1 and queue.approaching().progress == 0.0, "Отмена создала заказ без подхода")
	queue.advance(200.0 + walk)
	expect(queue.active().size() == 2 and orders.snapshot(&"1") == before, "Новый гость меняет старый чек")
	expect(orders.snapshot(&"3").arrived_at == 200.0 + walk, "Время прибытия не зафиксировано")
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	shift.set_shortcuts_visible(true)
	await process_frame
	await process_frame
	expect(shift.orders.snapshots().is_empty(), "До начала смены появились заказы")
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	var walker: Node3D = shift.guests._approaching
	expect(walker != null and shift.orders.snapshots().is_empty(), "Через старт появился чек до подхода")
	if walker == null:
		await AudioTestCleanup.finish(self, 1)
		return
	var start_x: float = walker.position.x
	var door: GuestDoor = shift.guests._door
	var landing: Vector3 = door.inside()
	var street: Vector3 = door.outside()
	var room: Node3D = shift.get_node("World/Kitchen/Room")
	expect(door.position.x == room.get_node("RightWall").position.x and landing.x < door.position.x and street.x > door.position.x,
		"Вход не перенесён в правую боковую стену")
	await physics_frame
	var query := PhysicsRayQueryParameters3D.create(landing + Vector3.UP, street + Vector3.UP, 1)
	expect(door.get_world_3d().direct_space_state.intersect_ray(query).is_empty(), "Дверной проём перекрывает стена")
	query.from += Vector3.BACK
	query.to += Vector3.BACK
	expect(not door.get_world_3d().direct_space_state.intersect_ray(query).is_empty(), "У правой стены открылась лишняя щель")
	shift.session.advance(walk * 0.24)
	expect(door.openness() > 0.94 and shift.orders.snapshots().is_empty(), "Входящий прошёл до открытия двери или получил чек в дверях")
	expect(absf(walker.position.z - door.position.z) < 0.02 and absf(walker.position.x - door.position.x) < 0.18, "Входящий миновал проём в боковой стене")
	shift.session.advance(walk * 0.26)
	expect(is_zero_approx(door.openness()), "Дверь не закрылась после входа")
	var mid_x: float = walker.position.x
	expect(mid_x < start_x and not walker.get_node("Number").visible and shift.orders.snapshots().is_empty(),
		"Гость не идёт справа налево или уже получил номер")
	expect(not walker.has_node("OrderVoice"), "Гость начал бормотать по дороге к стойке")
	await _capture_walk("walking")
	shift.session.pause()
	shift.session.advance(5.0)
	expect(walker.position.x == mid_x, "Гость продолжил подход в паузе")
	shift.session.resume()
	shift.session.advance(walk * 0.5)
	expect(shift.guests._guests.get(&"1") == walker and walker.position.x < mid_x and shift.receipt.has_node("ReceiptButton"),
		"Подошедший гость не получил чек")
	var first_voice := walker.get_node_or_null("OrderVoice") as AudioStreamPlayer3D
	expect(first_voice != null and first_voice.playing and first_voice.position.y > 1.5
		and first_voice.stream == GuestQueueView.ORDER_MURMUR and not (first_voice.stream as AudioStreamMP3).loop,
		"При заказе не звучит приложенное бормотание из позиции клиента")
	if first_voice != null:
		# Пространственный звук подключается к микшеру на следующем физическом тике.
		await physics_frame
		await physics_frame
		shift.session.pause()
		expect(first_voice.stream_paused, "Голос клиента продолжился на паузе")
		shift.session.resume()
		expect(not first_voice.stream_paused, "Голос клиента не возобновился после паузы")
		first_voice.stop()
		shift.guests.refresh()
		expect(walker.get_node("OrderVoice") == first_voice and not first_voice.playing, "Обновление чека перезапустило бормотание")
	await _capture_walk("ordered")
	expect(shift.orders.board_order(&"board_1") == &"1" and shift.orders.board_order(&"board_2").is_empty(),
		"Первый гость не получил первую свободную доску")
	var bar: ShaderMaterial = walker.get_node("Patience").material_override
	shift.session.advance(29.9)
	expect(float(bar.get_shader_parameter(&"remaining")) == 1.0, "До 30 секунд полоска не полная")
	shift.session.advance(0.1)
	expect(float(bar.get_shader_parameter(&"remaining")) == 1.0, "На отметке 30 секунд уже убыло терпение")
	shift.session.advance(1.0)
	expect(float(bar.get_shader_parameter(&"remaining")) < 1.0 and float(bar.get_shader_parameter(&"remaining")) > 0.0, "После 30 секунд полоска не убывает")
	shift.session.advance(19.0)
	var other_guest: Node3D = shift.guests._guests[&"2"]
	var second: ShaderMaterial = other_guest.get_node("Patience").material_override
	var second_voice := other_guest.get_node_or_null("OrderVoice") as AudioStreamPlayer3D
	expect(first_voice != null and second_voice != null and second_voice.playing
		and first_voice.pitch_scale < 1.0 and second_voice.pitch_scale > 1.0,
		"Соседние клиенты говорят с одинаковой скоростью")
	expect(shift.orders.board_order(&"board_2") == &"2", "Второй гость не получил свободную доску")
	expect(float(second.get_shader_parameter(&"remaining")) == 1.0 and float(bar.get_shader_parameter(&"remaining")) < 1.0, "Новый гость получил таймер другого гостя")
	shift.session.advance(30.0)
	expect(float(second.get_shader_parameter(&"remaining")) == 1.0, "Льготное время позднего гостя не считается от его появления")
	shift.session.advance(0.25)
	expect(float(second.get_shader_parameter(&"remaining")) < 1.0, "После 30 секунд позднего гостя полоска не убывает")
	var remaining: float = float(second.get_shader_parameter(&"remaining"))
	shift.session.pause()
	shift.session.advance(5.0)
	expect(float(second.get_shader_parameter(&"remaining")) == remaining, "Терпение ушло во время паузы")
	shift.session.resume()
	shift.session.advance(69.75)
	expect(shift.queue.active().size() == 2 and shift.orders.snapshot(&"3").is_empty(), "Два чека не ограничивают очередь")
	await click(shift.receipt.get_node("ReceiptButton2"))
	await click(shift.receipt.get_node("Modal/CenterContainer/Content/Cancel"))
	shift.session.advance(0.1)
	expect(shift.queue.active().size() == 1 and shift.guests._approaching == null, "Новый гость вошёл до ухода предыдущего")
	expect(second_voice != null and not second_voice.playing, "Отменивший заказ клиент продолжил бормотать")
	var opened_out: bool = false
	var reached_street: bool = false
	for tick: int in 120:
		shift.guests._process(0.1)
		opened_out = opened_out or door.openness() > 0.94
		var exit: Dictionary = shift.guests._departing.get(&"2", {})
		if not exit.is_empty():
			var guest: Node3D = exit.node
			if guest.position.x > door.position.x:
				reached_street = reached_street or absf(guest.position.z - door.position.z) < 0.01
		if shift.guests._departing.is_empty():
			break
		shift.session.advance(0.1)
		expect(shift.guests._approaching == null, "Вход и выход получили дверь одновременно")
	expect(opened_out and reached_street and shift.guests._departing.is_empty() and is_zero_approx(door.openness()), "Выход не открыл и не закрыл дверь")
	shift.session.advance(0.1)
	expect(shift.guests._approaching != null and shift.queue.active().size() == 1, "После освобождения двери не начался новый подход")
	shift.session.advance(walk + 0.01)
	expect(shift.orders.board_order(&"board_2") == &"3" and shift.orders.snapshot(&"4").is_empty(),
		"После подхода доску получил заказ вне очереди")
	expect(float(bar.get_shader_parameter(&"remaining")) == 0.0 and shift.orders.snapshot(&"1").state == "active", "Исчерпавший терпение исчез/не показан")
	var last_voice := shift.guests._guests[&"3"].get_node_or_null("OrderVoice") as AudioStreamPlayer3D
	expect(last_voice != null and last_voice.playing, "Следующий заказ без бормотания")
	shift.session.advance(600.0)
	expect(last_voice != null and not last_voice.playing, "Голос клиента продолжился в отчёте")
	var sample := SatisfactionModel.Sample.new()
	sample.expected = {&"plain_lavash": 1.0}
	sample.actual = sample.expected.duplicate()
	sample.categories = {&"plain_lavash": &"lavash"}
	sample.waited_seconds = 30.0
	expect(SatisfactionModel.evaluate(sample).penalties.waiting == 0.0, "Нет 30 секунд без штрафа")
	var late_orders := OrderService.new()
	late_orders.create_order(&"late", catalog, &"medium", [&"plain_lavash"])
	late_orders.configure_guest(&"late", 100.0, 120.0)
	var money := EconomyService.new()
	var stock: InventoryService = InventoryService.create(catalog, money).inventory
	var prep := PreparationService.new(late_orders, stock, catalog)
	prep.place_lavash(&"board_1", &"plain_lavash")
	var flow := OrderFulfillmentService.new(late_orders, prep, money, catalog)
	Folding.complete(flow, &"late")
	flow.pickup(&"late")
	flow.drop(&"grill_1")
	flow.advance(20.0, 120.0)
	flow.pickup(&"late")
	flow.drop(&"delivery_1")
	expect(not flow.serve(&"other") and money.revenue == 0.0, "Чужой номер получил оплату")
	expect(flow.serve(&"late") and flow.result(&"late").penalties.waiting == 0.0, "Ожидание считается от старта смены вместо прибытия")
	if failures == 0: print("PASS: очередь и терпение (%d проверок)" % checks)
	await AudioTestCleanup.finish(self,0 if failures == 0 else 1)


func _capture_walk(phase: String) -> void:
	if "--capture-kitchen-update" not in OS.get_cmdline_user_args():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://kitchen-update"))
	await RenderingServer.frame_post_draw
	expect(root.get_texture().get_image().save_png("user://kitchen-update/%s.png" % phase) == OK, "Не записан кадр подхода")
