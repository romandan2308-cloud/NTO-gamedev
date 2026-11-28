extends SceneTree

const LookSteps = preload("res://tests/support/kitchen_look_steps.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(15.0).timeout.connect(_on_timeout)
	if change_scene_to_file("res://game/shift/shift.tscn") != OK:
		await AudioTestCleanup.finish(self,1)
		return
	await process_frame
	await process_frame
	await physics_frame
	var shift := current_scene as ShiftController
	var rig: KitchenCameraRig = shift.get_node("World/Kitchen/CameraRig")
	var kitchen: Node3D = shift.get_node("World/Kitchen")
	_check_surface_materials(shift, kitchen.get_node("Room"))
	_check_fixtures(shift, kitchen)
	_expect(rig.scene_file_path.is_empty() and rig.owner == kitchen and rig.camera.owner == kitchen, "Камера должна редактироваться в сцене кухни")
	for marker: Node in rig.get_node("Views").get_children():
		_expect(marker is KitchenViewMarker and marker.owner == kitchen, "Маркер должен редактироваться в сцене кухни")
	_check_overview_drag(rig)
	var camera_id: int = rig.camera.get_instance_id()
	var kitchen_id: int = kitchen.get_instance_id()
	var node_count: int = kitchen.find_children("*", "", true, false).size()
	var ids: Dictionary[StringName, int] = {}
	var transforms: Dictionary[StringName, Transform3D] = {}
	var areas: Dictionary[StringName, KitchenFocusArea] = {}
	for node: Node in kitchen.find_children("*", "Area3D", true, false):
		var area := node as KitchenFocusArea
		if area != null and String(area.station_id).begins_with("fold:"):
			continue # Края блюда не являются рабочими станциями кухни.
		_expect(area != null and not area.station_id.is_empty(), "У рабочей зоны отсутствует ID")
		if area == null:
			continue
		_expect(not ids.has(area.station_id), "Повторный ID рабочей зоны: %s" % area.station_id)
		ids[area.station_id] = area.get_instance_id()
		transforms[area.station_id] = area.global_transform
		areas[area.station_id] = area
	_expect(areas.size() == 22, "Неполный набор рабочих зон")
	var rotisserie: Node3D = kitchen.get_node("Rotisserie")
	var left_spit: Node3D = rotisserie.get_node("Spit1")
	var right_spit: Node3D = rotisserie.get_node("Spit2")
	_expect(rotisserie.position.x > areas[&"grill_2"].position.x and rotisserie.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Вертел стоит слева от гриля или реагирует на взаимодействие")
	_expect(left_spit.has_node("Meat") and right_spit.has_node("Meat"), "На вертелах отсутствует мясо")
	var initial_angles := Vector2(left_spit.rotation.y, right_spit.rotation.y)
	await process_frame
	await process_frame
	_expect(left_spit.rotation.y > initial_angles.x and right_spit.rotation.y > initial_angles.y, "Вертела не вращаются в обычной сцене")
	for id: StringName in [&"board_1", &"board_2", &"grill_1", &"grill_2", &"delivery_1", &"delivery_2", &"cash_register", &"receipts", &"phone", &"trash", &"mystery_filling"]:
		_expect(areas.has(id), "Отсутствует обязательная зона %s" % id)
	var loaded: GameDataCatalog.LoadResult = GameDataCatalog.load_checked()
	_expect(loaded.is_valid(), "Не загружен ассортимент для проверки контейнеров")
	if loaded.is_valid():
		for ingredient: IngredientDefinition in loaded.catalog.ingredients:
			_expect(areas.has(ingredient.id), "У продукта нет контейнера: %s" % ingredient.id)
	_expect(rig.view_ids().size() == 5 and rig.has_view(&"phone") and not rig.has_view(&"preparation") and rig.current_view == &"overview", "Ошибочный набор ракурсов или общий вид не выбран")
	var return_button: Button = shift.get_node("Overlay/Navigation/ReturnToOverview")
	var outline: KitchenHoverOutline = shift.get_node("KitchenHoverOutline")
	var grill: KitchenFocusArea = areas[&"grill_1"]
	LookSteps.aim(rig, grill.global_position)
	var grill_pointer: Vector2 = rig.camera.unproject_position(grill.global_position)
	_send_motion(grill_pointer)
	await physics_frame
	await physics_frame
	var hint: Label = outline.get_node("ZoomHint")
	_expect(hint.is_visible_in_tree() and hint.text == "Приблизить" and hint.position.y > grill_pointer.y
		and hint.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Под курсором гриля нет неблокирующей подсказки")
	_expect(outline.visible and outline._target == grill and not outline._proxies.is_empty(), "Гриль не подсвечен в общем виде")
	_expect(rig.current_view == &"overview", "Наведение само переключило ракурс")
	var help: Button = shift.get_node("Overlay/Margin/Controls/StartShiftButton")
	_send_motion(help.get_global_rect().get_center())
	await physics_frame
	await physics_frame
	_expect(not hint.is_visible_in_tree() and not outline.visible
		and outline._mask.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Подсказка или контур видны над интерфейсом")
	_expect(not return_button.visible, "Стрелка видна в общем ракурсе")
	_expect(not rig.select_view(&"unknown"), "Неизвестный ракурс не отклонён")
	for id: StringName in [&"board_1", &"board_2", &"grill_1", &"grill_2", &"delivery_1", &"delivery_2", &"receipts", &"cash_register", &"phone", &"trash", &"mystery_filling"]:
		await _click_station(rig, areas[id])
		_expect(rig.current_view == areas[id].view_id, "Нажатие на 3D-зону не открывает её ракурс: %s" % id)
		if id == &"grill_1":
			_send_motion(rig.camera.unproject_position(grill.global_position))
			await physics_frame
			await physics_frame
			_expect(not hint.is_visible_in_tree(), "Подсказка показывается на уже открытом ракурсе")
		_expect(root.get_camera_3d() == rig.camera and rig.camera.get_instance_id() == camera_id, "Переключение создаёт или теряет камеру")
		_expect(kitchen.get_instance_id() == kitchen_id and kitchen.find_children("*", "", true, false).size() == node_count, "Переключение создаёт новые объекты кухни")
		for station_id: StringName in areas:
			_expect(areas[station_id].get_instance_id() == ids[station_id] and areas[station_id].global_transform == transforms[station_id], "Переключение меняет объект %s" % station_id)
		_expect(shift.session.phase == ShiftSession.Phase.READY and shift.session.shift_elapsed_seconds == 0.0, "Камера изменила состояние смены")
		if id == &"receipts":
			_expect(shift.receipt.is_open(), "Бумажный чек не открывается нажатием")
			await _click(shift.receipt.get_node("Modal/CenterContainer/Content/Close"))
		if id == &"cash_register":
			_expect(shift.fulfillment_panel.is_open(), "Касса не открывает выбор номера")
			_expect(not return_button.visible, "Стрелка видна поверх кассы")
			await _click(shift.fulfillment_panel._modal.find_child("Close", true, false))
		if rig.current_view != &"overview":
			await _click(return_button)
		_expect(rig.current_view == &"overview" and not return_button.visible, "Стрелка не вернула общий вид")
	await _click_station(rig, areas[&"grill_1"])
	_check_cursor_look(rig)
	await _click(shift.get_node("Overlay/Margin/Controls/StartShiftButton") as Button)
	await _click(shift.get_node("Overlay/Margin/Controls/PauseButton") as Button)
	await physics_frame
	await physics_frame
	_expect(not outline.visible, "Контур виден на паузе")
	_expect(paused and not kitchen.is_visible_in_tree(), "Кухня не скрывается на паузе")
	_expect(not return_button.visible, "Ракурсы доступны на паузе")
	await _click(shift.get_node("Overlay/PauseScreen/Center/Buttons/ResumeButton") as Button)
	_expect(not paused and kitchen.is_visible_in_tree() and rig.current_view == &"grill", "Продолжение теряет кухню или выбранный ракурс")
	await _click(return_button)
	_expect(rig.current_view == &"overview", "Нет возврата к общему виду после паузы")
	if _failures == 0:
		print("PASS: планировка кухни и ракурсы (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self,0 if _failures == 0 else 1)


func _check_fixtures(shift: ShiftController, kitchen: Node3D) -> void:
	var tree: Node3D = kitchen.get_node("Room/ChristmasTree")
	var tree_mesh: MeshInstance3D = tree.get_node("Branches")
	var bounds: AABB = _mesh_bounds(tree_mesh)
	var left_wall: AABB = _mesh_bounds(kitchen.get_node("Room/LeftWall"))
	var back_wall: AABB = _mesh_bounds(kitchen.get_node("Room/BackWall"))
	_expect(tree.global_position.x < -3.0 and tree.global_position.z < -2.5
		and bounds.position.x > left_wall.end.x and bounds.position.z > back_wall.end.z, "Ёлка должна быть в левом углу внутри стен")
	var baubles: MultiMeshInstance3D = tree.get_node("Baubles")
	var bulbs: MultiMeshInstance3D = tree.get_node("GarlandBulbs")
	_expect(baubles.multimesh.instance_count >= 12 and bulbs.multimesh.instance_count > 20
		and (bulbs.multimesh.mesh.material as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED,
		"На ёлке нет шаров или светящихся огней")
	var overview: Camera3D = shift._camera_rig.camera
	var star: MeshInstance3D = tree.get_node("Star")
	_expect(not overview.is_position_behind(star.global_position)
		and root.get_visible_rect().has_point(overview.unproject_position(star.global_position)), "Верхушка ёлки вышла за пределы общего кадра")
	var neon: Sprite3D = kitchen.get_node("Room/LeftWall/WallNeon")
	_expect(neon.texture != null and neon.global_basis.z.dot(Vector3.RIGHT) > 0.99, "Вывеска должна смотреть с левой стены в кухню")
	var trash: KitchenFocusArea = kitchen.get_node("Stations/Trash")
	var bin: AABB = _mesh_bounds(trash.get_node("Bin"))
	var cabinet: AABB = _mesh_bounds(kitchen.get_node("MainCounter/Cabinet"))
	_expect(bin.position.z >= cabinet.end.z, "Мусорка закрывает правый шкафчик")
	var hood: AABB = _mesh_bounds(kitchen.get_node("Hood"))
	var duct: AABB = _mesh_bounds(kitchen.get_node("HoodDuct"))
	var flange: AABB = _mesh_bounds(kitchen.get_node("HoodDuct/CeilingPlate"))
	var ceiling: MeshInstance3D = kitchen.get_node("Room/Ceiling")
	_expect(hood.intersects(duct) and duct.intersects(flange) and flange.intersects(_mesh_bounds(ceiling)), "Вытяжка не соединена с потолком")
	_check_ceiling_garland(ceiling)
	var clock: ShiftWallClock = shift.wall_clock
	_expect(clock.global_basis.z.normalized().is_equal_approx(Vector3.LEFT) and _mesh_bounds(clock.get_node("WallMount")).intersects(_mesh_bounds(kitchen.get_node("Room/RightWall"))), "Часы не закреплены параллельно правой стене")
	var rack: Node3D = kitchen.get_node("Stations/Receipts")
	var wall: AABB = _mesh_bounds(kitchen.get_node("Room/BackWallTop"))
	var rail: AABB = _mesh_bounds(rack.get_node("Rail"))
	for side: String in ["Left", "Right"]:
		var plate: AABB = _mesh_bounds(rack.get_node("Mount/" + side + "Plate"))
		var arm: AABB = _mesh_bounds(rack.get_node("Mount/" + side + "Arm"))
		var hanger: AABB = _mesh_bounds(rack.get_node("Mount/" + side + "Hanger"))
		_expect(rail.intersects(hanger) and hanger.intersects(arm) and arm.intersects(plate) and plate.intersects(wall),
			"Крепление рейки не соединяет её с кирпичной стеной: %s" % side)
	var left: Node3D = shift.get_node("World/ArtSample/LeftPendant")
	var right: Node3D = shift.get_node("World/ArtSample/RightPendant")
	_expect(is_equal_approx(left.position.x, kitchen.get_node("Stations/Board1").position.x) and is_equal_approx(right.position.x, kitchen.get_node("Stations/Board2").position.x), "Лампы не находятся над досками")
	_expect(left.get_node("WorkLight") is SpotLight3D and right.get_node("WorkLight") is SpotLight3D, "Одна из ламп не освещает стол")


func _check_ceiling_garland(ceiling: MeshInstance3D) -> void:
	var bulbs: MultiMesh = (ceiling.get_node("Garland/Bulbs") as MultiMeshInstance3D).multimesh
	var bounds: AABB = ceiling.get_aabb()
	var strand: MeshInstance3D = ceiling.get_node("Garland/Strand")
	var cable: AABB = strand.get_aabb()
	_expect(cable.position.x - bounds.position.x < 0.30 and bounds.end.x - cable.end.x < 0.30
		and cable.position.z - bounds.position.z < 0.30 and bounds.end.z - cable.end.z < 0.30
		and cable.end.y < bounds.position.y and cable.position.y > bounds.position.y - 0.40,
		"Провод не проходит по всему периметру под потолком")
	_expect(bulbs.instance_count > 80 and bulbs.use_colors
		and (bulbs.mesh.material as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED,
		"У гирлянды недостаточно разноцветных светящихся лампочек")
	var clips: MultiMesh = (ceiling.get_node("Garland/CeilingClips") as MultiMeshInstance3D).multimesh
	_expect(clips.instance_count > 16 and clips.mesh.get_aabb().size.y > bounds.position.y - cable.end.y,
		"Нет креплений от провода до потолка")


func _mesh_bounds(mesh: MeshInstance3D) -> AABB:
	return mesh.global_transform * mesh.get_aabb()


func _check_surface_materials(shift: ShiftController, room: Node3D) -> void:
	var floor_mesh: MeshInstance3D = shift.get_node("World/Floor/Mesh")
	var floor_material := floor_mesh.get_active_material(0) as ShaderMaterial
	_expect(floor_material != null and floor_material.resource_path == "res://assets/materials/kitchen_floor.tres",
		"В смене не используется материал напольной плитки")
	for wall_name: String in ["BackWall", "BackWallTop", "BackWallLeft", "BackWallRight", "LeftWall", "RightWall"]:
		var wall: MeshInstance3D = room.get_node(wall_name)
		var material: Material = wall.get_active_material(0)
		_expect(material != null and material.resource_path == "res://assets/materials/kitchen_brick.tres",
			"В смене не используется материал кирпича на %s" % wall_name)


func _click_station(rig: KitchenCameraRig, area: KitchenFocusArea) -> void:
	LookSteps.aim(rig, area.global_position)
	var position: Vector2 = rig.camera.unproject_position(area.global_position)
	_expect(not rig.camera.is_position_behind(area.global_position) and root.get_visible_rect().has_point(position), "Рабочая зона вне общего кадра: %s" % area.station_id)
	_send_click(position)
	await physics_frame
	await physics_frame
	await process_frame


func _check_overview_drag(rig: KitchenCameraRig) -> void:
	var base: Basis = rig.camera.basis
	var position: Vector3 = rig.camera.position
	LookSteps.motion(rig, Vector2(120, 85))
	rig._process(1.0)
	_expect(rig.camera.basis == base, "Общий вид вращается без ПКМ")
	LookSteps.drag(rig, Vector2(35, 30))
	var first_yaw: float = absf(rig._current_angles.y)
	_expect(first_yaw > 0.0 and rig.camera.position == position, "ПКМ не вращает камеру вокруг маркера")
	LookSteps.drag(rig, Vector2(420, 220))
	var near_edge: Vector2 = rig._current_angles
	LookSteps.drag(rig, Vector2(35, 30))
	_expect(absf(rig._current_angles.y - near_edge.y) < first_yaw * 0.25, "Горизонтальная чувствительность не уменьшается у края")
	_expect(absf(rig._current_angles.x - near_edge.x) < deg_to_rad(3.0), "Вертикальная чувствительность не уменьшается у края")
	LookSteps.drag(rig, Vector2(2000, 2000))
	_expect(is_equal_approx(rig._current_angles.y, -PI / 2.0), "Горизонтальный предел не равен 90°")
	_expect(is_equal_approx(asin(-rig.camera.basis.z.y), -deg_to_rad(rig.overview_down_degrees)), "Нижний предел не соблюдён")
	var held: Basis = rig.camera.basis
	LookSteps.motion(rig, Vector2(-90, -90))
	rig._process(1.0)
	_expect(rig.camera.basis == held, "Ракурс сдвинулся после отпускания ПКМ")
	LookSteps.drag(rig, Vector2(-2000, -2000))
	_expect(is_equal_approx(rig._current_angles.y, PI / 2.0) and is_equal_approx(asin(-rig.camera.basis.z.y), deg_to_rad(rig.overview_up_degrees)), "Левый или верхний предел не соблюдён")
	rig.select_view(&"grill")
	var focus: Basis = rig.camera.basis
	LookSteps.button(rig, true)
	_expect(not rig.overview_dragging and rig.camera.basis == focus, "ПКМ включает свободное вращение в ракурсе предмета")
	LookSteps.button(rig, false)
	rig.select_view(&"overview")
	_expect(is_equal_approx(rig._current_angles.y, PI / 2.0), "Переход к предмету сбросил выбранный угол общего вида")
	LookSteps.button(rig, true)
	_expect(rig.overview_dragging, "ПКМ не включил вращение после возврата")
	rig.set_cursor_look_enabled(false)
	_expect(not rig.overview_dragging, "Блокировка UI не отпустила указатель")
	rig.set_cursor_look_enabled(true)
	LookSteps.aim(rig, rig.to_global(rig.get_node("Views/overview").get_meta("target")))


func _check_cursor_look(rig: KitchenCameraRig) -> void:
	var marker: KitchenViewMarker = rig.get_node("Views/grill")
	var base: Basis = rig._base_basis
	var position: Vector3 = rig.camera.position
	var size: Vector2 = root.get_visible_rect().size
	for cursor: Vector2 in [Vector2.ZERO, size]:
		var motion := InputEventMouseMotion.new()
		motion.position = cursor
		motion.global_position = cursor
		root.push_input(motion, true)
		rig._process(2.0)
		var top_left: bool = cursor == Vector2.ZERO
		var pitch: float = marker.look_up_degrees if top_left else -marker.look_down_degrees
		var yaw: float = marker.look_left_degrees if top_left else -marker.look_right_degrees
		var expected: Basis = base * Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
		_expect(rig.camera.basis.is_equal_approx(expected), "Камера не учитывает настройки направления маркера")
		_expect(rig.camera.position == position, "Наклон изменил позицию камеры")


func _click(button: Button) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree():
		_expect(false, "Кнопка ракурса или управления недоступна")
		return
	_send_click(button.get_global_rect().get_center())
	await process_frame
	await process_frame


func _send_motion(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)


func _send_click(position: Vector2) -> void:
	_send_motion(position)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = position
		click.global_position = position
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.pressed = pressed
		root.push_input(click, true)


func _on_timeout() -> void:
	push_error("Проверка кухни не завершилась за 15 секунд")
	await AudioTestCleanup.finish(self,1)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
