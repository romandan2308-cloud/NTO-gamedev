extends "res://tests/integration/preparation_test.gd"

const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")


func _run() -> void:
	create_timer(25.0).timeout.connect(func() -> void: await AudioTestCleanup.finish(self, 1))
	_catalog = GameDataCatalog.load_checked().catalog
	await _open_working_scene()
	_shift._camera_rig.set_process(false)
	await _test_marks()
	await _test_mystery()
	if _failures == 0:
		print("PASS: цвет, форма и физика остатков (%d проверок)" % _checks)
	await AudioTestCleanup.finish(self, 0 if _failures == 0 else 1)


func _test_marks() -> void:
	var support: MeshInstance3D = _shift.get_node("World/Kitchen/MainCounter/Surface")
	var marks: Node3D = _shift.get_node("World/SurfaceDirt")
	var counter_point := Vector3(0.25, 1.031, 1.08)
	var cursor: Vector2 = _shift._camera_rig.camera.unproject_position(counter_point)
	_send_button(cursor, true)
	_shift.session.advance(0.45)
	_send_button(cursor, false)
	var model: PreparationService = _shift.preparation.model
	_expect(marks.get_child_count() == 1 and model.dirt.has_residue, "Пролив мышью не попал на стол")
	if marks.get_child_count() != 1:
		return
	var chicken_mark: SpillMark = marks.get_child(0).get_child(0)
	_near(model.spill_cost, 3.5, "Пролив изменил стоимость продукта")
	_near(_mass(), 0.0, "Остатки ошибочно попали на лаваш")
	_expect(marks.get_child(0).get_child_count() > 1, "Твёрдый продукт не рассыпался")
	_expect(chicken_mark.position.y > chicken_mark._landing.y + 0.1, "Твёрдый остаток появился без падения")

	model.spill(&"test:sauce", &"basic_sauce", counter_point, 0.3)
	model.spill(&"test:sauce2", &"basic_sauce", counter_point + Vector3(0.15, 0, 0), 0.3)
	_expect(marks.get_child_count() == 3, "Вторая клякса перекрыла другой продукт в той же клетке")
	if marks.get_child_count() != 3:
		return
	var sauce_mark: SpillMark = marks.get_child(1).get_child(0)
	var sauce_other: SpillMark = marks.get_child(2).get_child(0)
	_expect(chicken_mark.material_override.albedo_texture == PALETTE.food_material(&"chicken").albedo_texture
		and sauce_mark.material_override.albedo_color == PALETTE.colors[&"basic_sauce"], "Следы потеряли цвета продукта")
	_expect(sauce_mark.mesh.get_faces() != sauce_other.mesh.get_faces(), "Два соуса имеют один контур")
	var initial_scale: float = sauce_mark.scale.x
	for frame: int in range(16):
		await physics_frame
	_expect(sauce_mark.position.y <= sauce_mark._landing.y + 0.02, "Капля не опустилась к столу")
	var spill_age: float = sauce_mark._elapsed
	_shift.session.pause()
	for frame: int in range(4):
		await physics_frame
	_expect(sauce_mark._elapsed == spill_age, "Кляксы двигались при паузе")
	_shift.session.resume()
	for frame: int in range(35):
		await physics_frame
	_expect(sauce_mark.scale.x > initial_scale and is_equal_approx(sauce_mark.scale.x, 1.0) and sauce_mark._rebound == 0.0, "Соус не растёкся после падения")
	_expect(chicken_mark._rebound > 0.0 and not chicken_mark.is_physics_processing(), "Кусочек не отскочил и не осел")
	var age: float = chicken_mark._elapsed
	chicken_mark._elapsed = chicken_mark._flight + chicken_mark._rebound * 0.5
	chicken_mark._physics_process(0.0)
	_expect(chicken_mark.position.y > chicken_mark._landing.y, "Траектория отскока проходит через стол")
	chicken_mark._elapsed = age
	chicken_mark._physics_process(0.0)
	_expect(chicken_mark.global_position.y > support.global_position.y + support.mesh.get_aabb().end.y, "Остаток провалился сквозь стол")

	var board: MeshInstance3D = _shift.get_node("World/Kitchen/Stations/Board1/Board")
	var edge: Vector3 = board.to_global(Vector3(0.699, board.mesh.get_aabb().end.y, 0.42))
	model.spill(&"test:edge", &"garlic_sauce", edge, 0.3, SurfaceDirt.Surface.BOARD_1)
	_expect(marks.get_child_count() == 4, "Клякса на краю доски не появилась")
	if marks.get_child_count() == 4:
		var mark: SpillMark = marks.get_child(3).get_child(0)
		for point: Vector3 in mark.mesh.get_faces():
			var local: Vector3 = mark._landing + point
			_expect(Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), _shift.surface._outlines[1]), "Контур вышел за край доски")

	var move_filling := InputEventKey.new()
	move_filling.physical_keycode = KEY_S
	move_filling.pressed = true
	root.push_input(move_filling, true)
	_send_button(cursor, true)
	_shift.session.advance(1.0)
	_send_button(cursor, false)
	_expect(marks.get_child_count() == 4 and model.dirt.has_residue, "Лопаткой удалось убрать остатки со стола")

	for ingredient: StringName in [&"chicken", &"cucumber", &"carrot", &"fries"]:
		var mark: SpillMark = chicken_mark
		if ingredient != &"chicken":
			model.spill(StringName("shape:" + ingredient), ingredient, counter_point, 0.3)
			mark = marks.get_child(-1).get_child(0)
		var expected := IngredientPalette.piece_mesh(ingredient)
		_expect(mark.mesh.get_class() == expected.get_class()
			and mark.scale.y / mark.scale.x < IngredientPalette.piece_size(ingredient).y / IngredientPalette.piece_size(ingredient).x,
			"Остаток %s должен иметь форму начинки и быть сплюснутым" % ingredient)


func _test_mystery() -> void:
	var tray: KitchenFocusArea = _shift.get_node("World/Kitchen/Stations/Mystery")
	var fries: KitchenFocusArea = _shift.get_node("World/Kitchen/Stations/Ingredient_fries")
	_expect(is_equal_approx(tray.global_position.y, fries.global_position.y)
		and is_equal_approx(tray.global_position.z, fries.global_position.z) and tray.global_position.x > fries.global_position.x,
		"Таинственная начинка стоит вне ряда продуктов")
	var pieces: MultiMeshInstance3D = tray.get_node("StyledFood")
	var tray_mat: StandardMaterial3D = pieces.multimesh.mesh.material
	_expect(tray.global_position.y > 1.03 and tray_mat.emission_enabled, "Таинственная начинка не светится на столе")
	await _click_area(IngredientPalette.MYSTERY)
	var cost: float = _shift.economy.expenses
	var center: Vector2 = _board_point(Vector2(0.5, 0.5))
	_send_button(center, true)
	_shift.session.advance(0.9)
	_send_button(center, false)
	var filling: FillingView = _shift.get_node("World/Kitchen/Stations/Board1/DraftView/Filling")
	var layer: MultiMeshInstance3D = filling.get_node_or_null("mystery_filling")
	_expect(layer != null and filling.has_node("MysteryGlow"), "На лаваше не появилась таинственная начинка со светом")
	if layer != null:
		var material: StandardMaterial3D = layer.multimesh.mesh.material
		_expect(material.emission_enabled and material.emission == tray_mat.emission, "Контейнер и лаваш светятся разными цветами")
	_near(_shift.economy.expenses - cost, 3.0, "Источник таинственной начинки списал неверную стоимость")
	for frame: int in range(35):
		await physics_frame
	if "--capture-spills" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		var model: PreparationService = _shift.preparation.model
		model.spill(&"capture:carrot", &"carrot", Vector3(-0.30, 1.03, 1.46), 0.3)
		model.spill(&"capture:cheese", &"cheese_sauce", Vector3(0.0, 1.03, 1.47), 0.3)
		model.spill(&"capture:cucumber", &"cucumber", Vector3(0.28, 1.03, 1.46), 0.3)
		for frame: int in range(38):
			await physics_frame
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png("user://colored-spills.png") == OK, "Кадр не записан")
