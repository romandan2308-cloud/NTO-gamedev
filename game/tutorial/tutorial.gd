class_name TutorialController
extends ShiftController

# Только выбор контрольной точки; модели и ресурсы пересоздаются из чистой сцены.
static var checkpoint: int = 1
const MAX_STEP: int = 6
const TITLES: Array[String] = ["", "Знакомство", "Чек", "Доска", "Начинка", "Исправление", "Уборка"]
const LESSONS: Array[String] = ["",
	"Я на связи. Внизу — кнопки ракурсов. Открой общий вид и ответь по телефону слева: можно нажать на сам телефон или кнопку «Телефон».",
	"Открой чек №1 слева. Прочитай размер, состав и поджарку, затем закрой чек. При необходимости его можно открыть снова.",
	"Открой чек и закрепи его за доской 1. Закрой чек. Выбери обычный лаваш слева в кухне и нажми на доску 1 в ракурсе «Сборка».",
	"Выбери курицу в контейнере. Удерживай ЛКМ над лавашем и двигай мышь. Собери не меньше 100 единиц в нескольких клетках. Количество, шкала заполнения порции и покрытие видны справа.",
	"У края появилась учебная кучка. Выбери лопатку справа. Нажми на кучку слева и перетащи в центр, удерживая ЛКМ. Можно удалить начинку переключателем «Начинку из лаваша в отходы». Убери хотя бы 20 единиц из крайней клетки.",
	"Небольшое пятно на столе блокирует сборку. Выбери лопатку и удерживай ЛКМ над пятном перед досками. Перейди в «Уборка» и нажми на контейнер с вопросом — получишь порцию резерва. Мусор рядом — альтернатива без восстановления продукта."]
var step: int = 1
var explaining: bool = false
var _phone_answered: bool = false
var _receipt_seen: bool = false
var _receipt_read: bool = false
var _exercise_amount: float = 0.0
var _exercise_id: StringName
var _modal: ColorRect
var _lesson: Label
var _continue: Button
var _prompt: PanelContainer
var _prompt_label: Label

func _init() -> void:
	tutorial_mode = true

func _ready() -> void:
	super._ready()
	_build_guide()
	receipt.modal_changed.connect(func() -> void:
		if step == 2:
			if receipt.is_open(): _receipt_seen = true
			elif _receipt_seen: _receipt_read = true)
	get_node("Overlay/PhoneButton").pressed.connect(func() -> void: _phone_answered = true)
	interaction.world_pressed.connect(func(target: KitchenFocusArea, _position: Vector3) -> void:
		if target.station_id == &"phone": _phone_answered = true)
	_restore(clampi(checkpoint, 1, MAX_STEP))
	set_step(clampi(checkpoint, 1, MAX_STEP))

func _build_guide() -> void:
	_prompt = PanelContainer.new()
	_prompt.name = "TutorialPrompt"
	_prompt.position = Vector2(24, 410)
	_prompt.custom_minimum_size = Vector2(235, 220)
	_prompt.add_theme_stylebox_override("panel", get_node("Overlay/Margin").get_theme_stylebox("panel"))
	var box := VBoxContainer.new()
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
	_modal = ColorRect.new()
	_modal.name = "TutorialExplanation"
	_modal.color = Color(0.035, 0.045, 0.06, 1)
	get_node("Overlay").add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.position = Vector2(280, 140)
	content.custom_minimum_size = Vector2(720, 0)
	content.add_theme_constant_override("separation", 30)
	_modal.add_child(content)
	_lesson = Label.new()
	_lesson.name = "Lesson"
	_lesson.custom_minimum_size.x = 720
	_lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lesson.add_theme_font_size_override("font_size", 25)
	content.add_child(_lesson)
	_continue = Button.new()
	_continue.name = "Continue"
	_continue.custom_minimum_size.y = 56
	content.add_child(_continue)
	_continue.pressed.connect(continue_lesson)
	var back := Button.new()
	back.text = "В меню"
	back.custom_minimum_size.y = 44
	content.add_child(back)
	back.pressed.connect(func() -> void:
		checkpoint = 1
		_on_back_pressed())

func _process(delta: float) -> void:
	super._process(delta)
	observe()

func observe() -> void:
	if explaining or session.clock.paused: return
	var draft: Dictionary = preparation.model.draft(&"board_1")
	var complete: bool = false
	match step:
		1: complete = _phone_answered and _camera_rig.current_view == &"overview"
		2: complete = _receipt_read
		3: complete = orders.board_order(&"board_1") == &"1" and not draft.is_empty() and draft.lavash_id == &"plain_lavash"
		4: complete = not draft.is_empty() and draft.actual.get(&"chicken", 0.0) >= 99.9 and draft.occupied_cells >= 6
		5: complete = not draft.is_empty() and draft.id == _exercise_id and draft.cells[27] <= _exercise_amount - 19.9
		6: complete = not preparation.model.dirt.blocked and preparation.model.recycling.charges == 2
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
		surface.refresh()
	preparation.sync_views()
	explaining = true
	session.pause()
	_prompt.hide()
	_modal.show()
	if step > MAX_STEP:
		_lesson.text = "Первая часть обучения завершена: чек, лаваш, начинка, исправление и уборка.\nШаги 7–12 пока не подключены."
		_continue.text = "В меню"
	else:
		_lesson.text = "Владелец · %d/12 · %s\n\n%s\n\nОбъяснение: процессы приостановлены." % [step, TITLES[step], LESSONS[step]]
		_continue.text = "Попробовать"
		_prompt_label.text = "%d/12 · %s\n%s" % [step, TITLES[step], ["", "Общий вид → телефон.", "Открой и закрой чек №1.", "Привяжи №1 → доска 1 → обычный лаваш.", "Курица: 100 ед., не менее 6 клеток.", "Лопатка: убрать 20 ед. с левого края.", "Собери пятно → контейнер с вопросом."][step]]

func continue_lesson() -> void:
	if not explaining: return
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
# к существующему блюду. Возврат не накапливает учебные списания/заряды.
func _restore(value: int) -> void:
	if value >= 4: orders.bind_board(&"1", &"board_1")
	if value >= 4: preparation.model.place_lavash(&"board_1", &"plain_lavash")
	if value >= 5:
		for index: int in range(10):
			var uv := Vector2(0.3 + 0.1 * (index % 5), 0.4 + 0.2 * floorf(index / 5.0))
			preparation.model.apply_meat(StringName("tutorial:base:%d" % index), &"board_1", uv, 0.3)
