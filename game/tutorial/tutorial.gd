class_name TutorialController
extends ShiftController

# Только выбор контрольной точки; модели и ресурсы пересоздаются из чистой сцены.
static var checkpoint: int = 1
const MAX_STEP: int = 12
const TITLES: Array[String] = ["", "Знакомство", "Чек", "Доска", "Начинка", "Исправление", "Таинственная начинка", "Овощи и соус", "Сгибы", "Перенос", "Гриль", "Выдача", "Начало смены"]
const LESSONS: Array[String] = ["",
	"Я на связи. Нажми на телефон слева или на кнопку «Телефон». Чтобы вернуться из приближения к общему виду, нажми стрелку внизу.",
	"Заказ висит на рейке. Открой увеличенный чек номер один кнопкой слева. Прочитай размер, состав и поджарку, затем закрой чек.",
	"Первый заказ уже на доске один. Выбери обычный лаваш слева и нажми на доску с номером заказа в ракурсе «Сборка».",
	"Выбери курицу в контейнере. Удерживай ЛКМ над лавашем и двигай мышь. Собери не меньше 100 единиц в нескольких клетках. Количество, шкала заполнения порции и покрытие видны справа.",
	"У края появилась учебная кучка. Выбери лопатку справа. Нажми на кучку слева и перетащи в центр, удерживая ЛКМ. Можно удалить начинку переключателем «Начинку из лаваша в отходы». Убери хотя бы 20 единиц из крайней клетки.",
	"Капли и кусочки, которые упали мимо лаваша, остаются на столе. Готовить можно дальше. Найди на столе контейнер со светящейся таинственной начинкой и нажми на него.",
	"Добавь 30 единиц свежего огурца и 20 базового соуса, проводя по лавашу. Покрытие соуса — не меньше 25%. Состав можно перечитать в чеке.",
	"Открой «Блюдо №1» → «Свернуть на доске». Справа появится кнопка следующего сгиба. Нажимай её или выделенный край лаваша. Дождись каждого шага: левый край, правый, нижний и скручивание.",
	"До переноса вернись стрелкой к общему виду, нажми на гриль и выбери обычный режим первого места. Вернись через общий вид к доске и нажми на свёрнутое блюдо: оно окажется в руках, камера покажет общий вид. Нажми на место «Гриль 1».",
	"Следи за зелёной полоской гриля сверху. Когда она станет красной и начнёт пульсировать, прозвучит сигнал. Нажми на блюдо, чтобы снять его. При передержке блюдо подгорит и шаг можно будет восстановить.",
	"Положи блюдо на «Выдача 1». Нажми на кассу и выбери номер 1 (или «Блюдо №1» слева). Нажми «Выдать с подноса». Прочитай оценку и причины, затем закрой отзыв.",
	"Учебный заказ закончен. Следи за запасами в контейнерах; лишние продукты можно отключить через «Меню продуктов». Поставка задерживается до закрытия, обычный лаваш и платная таинственная начинка доступны всегда. Учебные расходы будут сброшены. Нажми «Подготовиться к смене», проверь меню и отдельно подтверди «Начать смену»."]
var step: int = 1
var explaining: bool = false
var _phone_answered: bool = false
var _receipt_seen: bool = false
var _receipt_read: bool = false
var _mode_chosen: bool = false
var _feedback_seen: bool = false
var _failed: bool = false
var _exercise_amount: float = 0.0
var _exercise_id: StringName
var _explanation_voice: AudioStreamPlayer
var _modal: ColorRect
var _lesson_caption: Label
var _lesson_title: Label
var _lesson_progress: ProgressBar
var _lesson: Label
var _continue: Button
var _prompt: PanelContainer
var _prompt_label: Label

func _init() -> void:
	tutorial_mode = true

func _ready() -> void:
	super._ready()
	_explanation_voice = AudioStreamPlayer.new()
	_explanation_voice.process_mode = Node.PROCESS_MODE_ALWAYS
	_explanation_voice.volume_db = -3.0
	add_child(_explanation_voice)
	_build_guide()
	receipt.modal_changed.connect(func() -> void:
		if step == 2:
			if receipt.is_open(): _receipt_seen = true
			elif _receipt_seen: _receipt_read = true)
	get_node("Overlay/PhoneButton").pressed.connect(func() -> void: _phone_answered = true)
	interaction.world_pressed.connect(func(target: KitchenFocusArea, _position: Vector3) -> void:
		if target.station_id == &"phone": _phone_answered = true)
	grill._choices[0].item_selected.connect(func(_index: int) -> void:
		if step == 9 and fulfillment.at_slot(&"grill_1").is_empty(): _mode_chosen = true)
	_restore(clampi(checkpoint, 1, MAX_STEP))
	set_step(clampi(checkpoint, 1, MAX_STEP))

func _build_guide() -> void:
	_prompt = PanelContainer.new()
	_prompt.name = "TutorialPrompt"
	_prompt.custom_minimum_size = Vector2(235, 150)
	_prompt.add_theme_stylebox_override("panel", get_node("Overlay/Margin").get_theme_stylebox("panel"))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_prompt.add_child(box)
	_prompt_label = Label.new()
	_prompt_label.custom_minimum_size.x = 203
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_label.add_theme_font_size_override("font_size", 17)
	box.add_child(_prompt_label)
	var retry := Button.new()
	retry.name = "Retry"
	retry.text = "Восстановить шаг"
	retry.custom_minimum_size.y = 44
	box.add_child(retry)
	retry.pressed.connect(restart_checkpoint)
	get_node("Overlay").add_child(_prompt)
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_prompt.offset_left = 24.0
	_prompt.offset_right = 259.0
	_prompt.offset_top = -185.0
	_prompt.offset_bottom = -35.0
	_modal = ColorRect.new()
	_modal.name = "TutorialExplanation"
	_modal.color = InterfaceStyle.BACKDROP
	get_node("Overlay").add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var artwork := TextureRect.new()
	artwork.texture = preload("res://assets/textures/ui/menu_rainy_kiosk.png")
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.modulate = Color(0.40, 0.42, 0.45)
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(artwork)
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := InterfaceStyle.centered_card(_modal)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 678
	content.add_theme_constant_override("separation", 14)
	card.add_child(content)
	_lesson_caption = Label.new()
	_lesson_caption.theme_type_variation = &"UiAccent"
	_lesson_caption.add_theme_font_size_override("font_size", 16)
	content.add_child(_lesson_caption)
	_lesson_title = Label.new()
	_lesson_title.theme_type_variation = &"UiHeading"
	_lesson_title.add_theme_font_size_override("font_size", 38)
	content.add_child(_lesson_title)
	_lesson_progress = ProgressBar.new()
	_lesson_progress.max_value = MAX_STEP
	_lesson_progress.custom_minimum_size.y = 6
	_lesson_progress.show_percentage = false
	_lesson_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_lesson_progress)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 160
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_lesson = Label.new()
	_lesson.name = "Lesson"
	_lesson.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lesson.add_theme_font_size_override("font_size", 21)
	_lesson.add_theme_constant_override("line_spacing", 6)
	scroll.add_child(_lesson)
	var state := Label.new()
	state.text = "Игра приостановлена на время объяснения"
	state.theme_type_variation = &"UiMuted"
	state.add_theme_font_size_override("font_size", 16)
	content.add_child(state)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)
	var back := Button.new()
	back.text = "В меню"
	back.custom_minimum_size = Vector2(148, 49)
	actions.add_child(back)
	back.pressed.connect(func() -> void:
		checkpoint = 1
		_on_back_pressed())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(spacer)
	_continue = Button.new()
	_continue.name = "Continue"
	_continue.theme_type_variation = &"PrimaryAction"
	_continue.custom_minimum_size = Vector2(238, 49)
	actions.add_child(_continue)
	_continue.pressed.connect(continue_lesson)

func _process(delta: float) -> void:
	super._process(delta)
	observe()

func observe() -> void:
	if explaining or session.clock.paused: return
	var draft: Dictionary = preparation.model.draft(&"board_1")
	var dish: Dictionary = fulfillment.dish(&"1")
	if step >= 8 and step <= 11 and not dish.is_empty() and (dish.readiness == DishModel.Readiness.BURNT or dish.falls > 0):
		fail_lesson("Блюдо подгорело или упало. Восстановим учебный шаг и попробуем снова.")
		return
	var complete: bool = false
	match step:
		1: complete = _phone_answered and _camera_rig.current_view == &"overview"
		2: complete = _receipt_read
		3: complete = orders.board_order(&"board_1") == &"1" and not draft.is_empty() and draft.lavash_id == &"plain_lavash"
		4: complete = not draft.is_empty() and draft.actual.get(&"chicken", 0.0) >= 99.9 and draft.occupied_cells >= 6
		5: complete = not draft.is_empty() and draft.id == _exercise_id and draft.cells[27] <= _exercise_amount - 19.9
		6: complete = interaction.selected_ingredient_id == IngredientPalette.MYSTERY
		7: complete = not draft.is_empty() and draft.actual.get(&"cucumber", 0.0) >= 29.9 and draft.actual.get(&"basic_sauce", 0.0) >= 19.9 and draft.sauce_coverage.get(&"basic_sauce", 0.0) >= 0.25
		8: complete = not dish.is_empty() and dish.readiness == DishModel.Readiness.FOLDED
		9:
			if not dish.is_empty() and dish.location_id == &"grill_1":
				if not _mode_chosen: fail_lesson("Режим выбирается до укладки. Восстанови шаг: сначала «Гриль», затем перенос.")
				else: complete = true
		10: complete = not dish.is_empty() and dish.readiness == DishModel.Readiness.COOKED and dish.location_id == &"held"
		11:
			if orders.snapshot(&"1").state == "served" and fulfillment_panel.is_open(): _feedback_seen = true
			complete = orders.snapshot(&"1").state == "served" and _feedback_seen and not fulfillment_panel.is_open()
	if complete: set_step(step + 1)

func set_step(value: int) -> void:
	step = value
	if step <= MAX_STEP: checkpoint = step
	if step == 5:
		preparation.model.apply_meat(&"tutorial:exercise", &"board_1", Vector2(0.05, 0.5), 0.9)
		var dish: Dictionary = preparation.model.draft(&"board_1")
		_exercise_amount = dish.cells[27]
		_exercise_id = dish.id
	if step == 6:
		preparation.model.spill(&"tutorial:spill", &"chicken", Vector3(0, 1.031, 1.1), 0.15)
	preparation.sync_views()
	explaining = true
	session.pause()
	_prompt.hide()
	_modal.show()
	_lesson_caption.text = "Владелец · Урок %d из %d" % [mini(step, MAX_STEP), MAX_STEP]
	_lesson_progress.value = mini(step, MAX_STEP)
	(_lesson.get_parent() as ScrollContainer).scroll_vertical = 0
	if step > MAX_STEP:
		_lesson_title.text = "Обучение завершено"
		_lesson.text = ""
		_continue.text = "В меню"
	else:
		_lesson_title.text = TITLES[step]
		_lesson.text = LESSONS[step]
		_explanation_voice.stream = load("res://assets/audio/lesson%02d.wav" % step)
		_explanation_voice.play()
		_continue.text = "Подготовиться к смене" if step == 12 else "Попробовать"
		_prompt_label.text = "%d/12 · %s\n%s" % [step, TITLES[step], ["", "Общий вид → телефон.", "Открой и закрой чек №1.", "Выбери обычный лаваш и положи на доску 1.", "Курица: 100 ед., не менее 6 клеток.", "Лопатка: убрать 20 ед. с левого края.", "Выбери светящуюся начинку на столе.", "Огурец 30, базовый соус 20, покрытие 25%.", "Нажимай кнопку шага или подсвеченный край.", "Режим → захват → гриль 1.", "Сигнал → снять готовое блюдо.", "Поднос → касса → выдать → прочитать и закрыть отзыв.", "Запасы и меню. Чистая самостоятельная смена."][step]]

func continue_lesson() -> void:
	if not explaining: return
	_explanation_voice.stop()
	_explanation_voice.stream = null
	if _failed:
		restart_checkpoint()
		return
	if step == 12:
		checkpoint = 1
		get_tree().paused = false
		get_tree().change_scene_to_file("res://game/shift/shift.tscn")
		return
	if step > MAX_STEP:
		checkpoint = 1
		_on_back_pressed()
		return
	explaining = false
	_modal.hide()
	session.resume()
	_prompt.show()

func restart_checkpoint() -> void:
	checkpoint = mini(step, MAX_STEP)
	get_tree().paused = false
	get_tree().reload_current_scene()

# Каноническое состояние начала каждого урока: полная новая модель, не добавка
# к существующему блюду. Возврат не накапливает учебные списания.
func _restore(value: int) -> void:
	if value >= 4: preparation.model.place_lavash(&"board_1", &"plain_lavash")
	if value >= 5:
		for index: int in range(10):
			var uv := Vector2(0.3 + 0.1 * (index % 5), 0.4 + 0.2 * floorf(index / 5.0))
			preparation.model.apply_meat(StringName("tutorial:base:%d" % index), &"board_1", uv, 0.3)

	if value >= 8:
		for index: int in range(20):
			var uv := Vector2(0.25 + 0.1 * (index % 5), 0.25 + 0.15 * floorf(index / 5.0))
			preparation.model.apply_ingredient(StringName("tutorial:veg:%d" % index), &"board_1", &"cucumber", uv, 0.15)
			preparation.model.apply_ingredient(StringName("tutorial:sauce:%d" % index), &"board_1", &"basic_sauce", uv, 0.1)
	if value >= 9:
		for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
			fulfillment.fold_edge(&"1", edge)
			session.advance(DishModel.GEOMETRY.fold_seconds)
	if value >= 10:
		fulfillment.pickup(&"1")
		fulfillment.drop(&"grill_1")
	if value >= 11:
		session.advance(20.0)
		fulfillment.pickup(&"1")
	if value >= 12:
		fulfillment.drop(&"delivery_1")
		fulfillment.serve(&"1")

func fail_lesson(message: String) -> void:
	_failed = true
	explaining = true
	session.pause()
	_prompt.hide()
	_modal.show()
	_lesson_caption.text = "Владелец · Повтор урока %d из %d" % [step, MAX_STEP]
	_lesson_title.text = TITLES[step]
	_lesson.text = message
	_continue.text = "Восстановить шаг"

func _exit_tree() -> void:
	if is_instance_valid(_explanation_voice):
		_explanation_voice.stop()
		_explanation_voice.stream = null
	super._exit_tree()
