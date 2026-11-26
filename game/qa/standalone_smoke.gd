extends Node
var errors: int = 0
@onready var root: Window = get_tree().root
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("run")
func run() -> void:
	get_tree().change_scene_to_file("res://game/ui/main_menu.tscn")
	await settle()
	await click(get_tree().current_scene.get_node("Center/Menu/TutorialButton"))
	var tutorial: Node = get_tree().current_scene
	check(tutorial.tutorial_mode and tutorial._lesson.is_visible_in_tree(),"Нет текста обучения")
	for button: Node in tutorial._modal.find_children("*","Button",true,false):
		if button.text == "В меню":
			await click(button)
			break
	await click(get_tree().current_scene.get_node("Center/Menu/StartButton"))
	await get_tree().scene_changed
	await settle()
	var shift: Node = get_tree().current_scene
	shift.set_process(false)
	await click(shift.get_node("Overlay/Margin/Controls/StartShiftButton"))
	shift.session.advance(shift.queue.rules.approach_seconds)
	var order: Dictionary = shift.orders.snapshot(&"1")
	if order.get("state") != "active":
		check(false, "Гость не дошёл до стойки в автономной сборке")
		get_tree().quit(1)
		return
	for line: Dictionary in order.lines:
		if String(line.id).ends_with("lavash"): shift.preparation.model.place_lavash(&"board_1",line.id)
	for line: Dictionary in order.lines:
		if not shift.preparation.model.can_apply(line.id): continue
		for index: int in range(20):
			shift.preparation.model.apply_ingredient(StringName("binary:%s:%d" % [line.id,index]),&"board_1",line.id,Vector2(0.25+0.1*(index%5),0.25+0.15*floorf(index/5.0)),line.amount/shift.preparation.model.source(line.id).rate/20.0)
	for edge: StringName in [&"left",&"right",&"bottom",&"roll"]:
		shift.fulfillment.fold_edge(&"1",edge)
		shift.session.advance(0.45)
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"grill_1")
	shift.session.advance(shift.fulfillment.dish(&"1").heat_target)
	shift.fulfillment.pickup(&"1")
	shift.fulfillment.drop(&"delivery_1")
	check(shift.fulfillment.serve(&"1") and shift.economy.revenue>0,"В автономной сборке не выполнена выдача")
	shift.session.advance(600.0)
	await settle()
	check(shift.report.visible and get_tree().paused,"Нет финального отчёта")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://qa_report.png")
	await click(shift.report.get_node("ReplayButton"))
	await click(shift.report.get_node("RunChoice").find_child("Direct",true,false))
	shift = get_tree().current_scene
	check(not get_tree().paused and shift.economy.expenses == 0.0 and shift.orders.snapshots().is_empty(),"Повтор автономной сборки наследует состояние")
	shift._on_back_pressed()
	await settle()
	var until: int = Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<until: await get_tree().create_timer(0.03,true,false,true).timeout
	var result := FileAccess.open("user://qa_result.json",FileAccess.WRITE)
	result.store_string(JSON.stringify({"errors":errors,"engine":Engine.get_version_info().string,"scenario":"tutorial entry, cooked/paid dish, report, replay, clean state"},"\t"))
	if errors == 0: print("PASS: автономная сборка — обучение, выдача, отчёт, повтор")
	get_tree().quit(0 if errors==0 else 1)
func settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
func click(button: Button) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event,true)
	await settle()
func check(value: bool, message: String) -> void:
	if not value:
		errors+=1
		push_error(message)
