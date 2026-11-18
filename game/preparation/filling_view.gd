class_name FillingView
extends Node3D

# Provisional visual scale. The recipe still uses the exact amount in each cell.
const CELL_COUNT: int = PreparationService.COLUMNS * PreparationService.ROWS
const CELL_SIZE: Vector2 = PreparationService.LAVASH_SIZE / Vector2(PreparationService.COLUMNS, PreparationService.ROWS)
const PIECE_AMOUNT: float = 4.5
const LANDING_ORDER: Array[int] = [1, 4, 0, 5, 3, 2]
const TIERS: int = 4
const MAX_PIECES: int = 6 * TIERS
const SHEET_TOP: float = 0.009
const PIECE_HEIGHT: float = 0.032
const SAUCE_HEIGHT: float = 0.004
const GRAVITY: float = 9.81
const RESTITUTION: float = 0.20
const PALETTE: IngredientPalette = preload("res://data/balance/ingredient_palette.tres")

class Piece:
	var batch: MultiMesh
	var index: int
	var center: Vector3
	var size: Vector3
	var rotation: Vector3
	var elapsed: float
	var fall_time: float
	var bounce_time: float
	var start_offset: Vector2
	var roll_offset: Vector2
	var spin: Vector3

	func transform() -> Transform3D:
		if elapsed < 0.0:
			return Transform3D(Basis.from_scale(Vector3.ZERO), center)
		var offset: Vector2
		var height: float
		if elapsed < fall_time:
			var fraction: float = elapsed / fall_time
			offset = start_offset.lerp(roll_offset, fraction)
			height = 0.5 * GRAVITY * (fall_time * fall_time - elapsed * elapsed)
		else:
			var bounce: float = minf(elapsed - fall_time, bounce_time)
			var remaining: float = 1.0 - bounce / bounce_time
			offset = roll_offset * remaining * remaining
			height = 0.5 * GRAVITY * bounce * (bounce_time - bounce)
		var tilt: Vector3 = spin * maxf(0.0, fall_time + bounce_time - elapsed)
		return Transform3D(Basis.from_euler(rotation + tilt).scaled_local(size),
			center + Vector3(offset.x, height, offset.y))


class SauceDrop:
	var mark: SpillMark
	var index: int
	var resting: Transform3D
	var replaces_patch: bool


var _layers: Dictionary[StringName, MultiMesh] = {}
var _snapshot: Dictionary = {}
var _pieces: Dictionary[StringName, Dictionary] = {}
var _airborne: Array[Piece] = []
var _sauce_drops: Dictionary[StringName, Dictionary] = {}
var _rng := RandomNumberGenerator.new()
var settled_top: float = SHEET_TOP
var _mystery_light: OmniLight3D


func _ready() -> void:
	set_physics_process(false)


func sync(state: Dictionary, exposed: bool, pour_from: Vector2) -> void:
	visible = exposed
	var on_board: bool = state.get("location_id") in [&"board_1", &"board_2"]
	if not exposed or not on_board:
		_settle_all()
	if not exposed or not on_board or state.fold_remaining > 0.0 or state.fold_step > 0:
		for sauce: StringName in _sauce_drops:
			for cell: int in _sauce_drops[sauce].keys():
				_settle_sauce(sauce, cell)
	if not exposed or _snapshot == state.layers:
		return
	var previous: Dictionary = _snapshot
	_snapshot = state.layers
	var pouring: bool = on_board and pour_from.is_finite()
	var pour_position: Vector2 = (pour_from - Vector2(0.5, 0.5)) * PreparationService.LAVASH_SIZE
	var solids: Array[StringName] = []
	var sauces: Array[StringName] = []
	var counts: Dictionary[StringName, int] = {}
	var next_pieces: Dictionary[StringName, Dictionary] = {}
	for ingredient: StringName in _snapshot:
		var sauce: bool = state.categories[ingredient] == &"sauce"
		if not _layers.has(ingredient):
			_layers[ingredient] = _make_layer(ingredient, sauce)
			if sauce:
				_sauce_drops[ingredient] = {}
		if sauce:
			sauces.append(ingredient)
		else:
			solids.append(ingredient)
			next_pieces[ingredient] = {}
		counts[ingredient] = 0
	_airborne.clear()
	settled_top = SHEET_TOP
	for cell: int in range(CELL_COUNT):
		var top: float = _arrange_solids(cell, solids, counts, next_pieces, pouring, pour_position)
		for sauce: StringName in sauces:
			if _snapshot[sauce][cell] < DishModel.GEOMETRY.sauce_visible_minimum:
				continue
			var before: float = previous[sauce][cell] if previous.has(sauce) else 0.0
			var applied: bool = pouring and _snapshot[sauce][cell] > before
			_arrange_sauce(sauce, cell, counts[sauce], top, before, pour_position if applied else Vector2.INF)
			counts[sauce] += 1
			top += SAUCE_HEIGHT
		settled_top = maxf(settled_top, top)
	for ingredient: StringName in _layers:
		_layers[ingredient].visible_instance_count = counts.get(ingredient, 0)
	_pieces = next_pieces
	_sync_mystery_light()
	set_physics_process(not _airborne.is_empty())


func _arrange_sauce(sauce: StringName, cell: int, index: int, top: float, before: float, pour_position: Vector2) -> void:
	var batch: MultiMesh = _layers[sauce]
	var center: Vector2 = _cell_center(cell)
	var size := Vector3(CELL_SIZE.x * 0.90, SAUCE_HEIGHT, CELL_SIZE.y * 0.90)
	var landing := Vector3(center.x, top + SAUCE_HEIGHT / 2.0, center.y)
	var drop: SauceDrop = _sauce_drops[sauce].get(cell)
	if drop == null and pour_position.is_finite():
		drop = SauceDrop.new()
		drop.replaces_patch = before < DishModel.GEOMETRY.sauce_visible_minimum
		var mark := SpillMark.new()
		mark.mesh = batch.mesh
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.settled.connect(_settle_sauce.bind(sauce, cell), CONNECT_ONE_SHOT)
		add_child(mark)
		var offset: Vector2 = pour_position - center
		mark.launch_liquid(landing, Vector3(offset.x, 0.0, offset.y), _rng, size)
		drop.mark = mark
		_sauce_drops[sauce][cell] = drop
	var resting := Transform3D(Basis.from_scale(size), landing)
	if drop != null:
		drop.index = index
		drop.resting = resting
		# A fresh patch lands with the drop. Further drops spread over the existing sauce.
		drop.mark.retarget(landing if drop.replaces_patch else landing + Vector3.UP * 0.0015)
		if drop.replaces_patch:
			resting.basis = Basis.from_scale(Vector3.ZERO)
	batch.set_instance_transform(index, resting)


func _settle_sauce(sauce: StringName, cell: int) -> void:
	var drop: SauceDrop = _sauce_drops[sauce][cell]
	_layers[sauce].set_instance_transform(drop.index, drop.resting)
	drop.mark.hide()
	drop.mark.set_physics_process(false)
	drop.mark.queue_free()
	_sauce_drops[sauce].erase(cell)


func _sync_mystery_light() -> void:
	var pieces: Dictionary = _pieces.get(IngredientPalette.MYSTERY, {})
	if pieces.is_empty():
		if _mystery_light != null:
			_mystery_light.hide()
		return
	if _mystery_light == null:
		_mystery_light = PALETTE.mystery_light()
		_mystery_light.name = "MysteryGlow"
		add_child(_mystery_light)
	var center := Vector3.ZERO
	for piece: Piece in pieces.values():
		center += piece.center
	_mystery_light.position = center / pieces.size() + Vector3.UP * 0.13
	_mystery_light.show()


func _arrange_solids(cell: int, solids: Array[StringName], counts: Dictionary[StringName, int],
		next_pieces: Dictionary[StringName, Dictionary], pouring: bool, pour_position: Vector2) -> float:
	var center: Vector2 = _cell_center(cell)
	var heights: Array[float] = [SHEET_TOP, SHEET_TOP, SHEET_TOP, SHEET_TOP, SHEET_TOP, SHEET_TOP]
	var slot: int = 0
	# Give each ingredient a spot before representing more of the same ingredient.
	for portion: int in range(MAX_PIECES):
		var placed: bool = false
		for ingredient: StringName in solids:
			var amount: float = _snapshot[ingredient][cell] - portion * PIECE_AMOUNT
			if amount <= 0.0 or slot == MAX_PIECES:
				continue
			var key := Vector2i(cell, portion)
			var existing: Dictionary = _pieces.get(ingredient, {})
			var piece: Piece = existing.get(key)
			_rng.seed = hash(Vector3i(cell, portion, ingredient.hash()))
			var lane: int = LANDING_ORDER[(slot + cell) % LANDING_ORDER.size()]
			@warning_ignore("integer_division")
			var tier: int = slot / LANDING_ORDER.size()
			var spread := Vector2(
				(float(lane % 3) - 1.0) * CELL_SIZE.x * 0.29 + _rng.randf_range(-0.009, 0.009),
				(-0.22 if lane < 3 else 0.22) * CELL_SIZE.y + _rng.randf_range(-0.009, 0.009))
			var size: Vector3 = _piece_size(ingredient) * clampf(sqrt(amount / PIECE_AMOUNT), 0.45, 1.0)
			var half_diagonal: float = Vector2(size.x, size.z).length() * 0.5
			var boundary: Vector2 = CELL_SIZE * 0.5 - Vector2.ONE * half_diagonal
			spread = spread.clamp(-boundary, boundary)
			var landing: Vector2 = center + spread
			var angle: float = _rng.randf_range(-PI, PI)
			if piece == null:
				piece = Piece.new()
				var drop: float = _rng.randf_range(0.23, 0.40)
				piece.fall_time = sqrt(2.0 * drop / GRAVITY)
				piece.bounce_time = 2.0 * piece.fall_time * RESTITUTION
				piece.elapsed = -0.014 * float(portion % 6) if pouring else piece.fall_time + piece.bounce_time
				piece.start_offset = (pour_position - landing).limit_length(0.09) if pouring else Vector2.ZERO
				piece.roll_offset = -spread * 0.38
				piece.spin = Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-6.0, 6.0), _rng.randf_range(-5.0, 5.0))
				piece.batch = _layers[ingredient]
			piece.index = counts[ingredient]
			piece.center = Vector3(landing.x, heights[lane] + size.y * 0.5, landing.y)
			piece.size = size
			piece.rotation = Vector3(0.0, angle + 0.7 * tier, 0.0)
			heights[lane] += size.y
			next_pieces[ingredient][key] = piece
			piece.batch.set_instance_transform(piece.index, piece.transform())
			if piece.elapsed < piece.fall_time + piece.bounce_time:
				_airborne.append(piece)
			counts[ingredient] += 1
			slot += 1
			placed = true
		if not placed or slot == MAX_PIECES:
			break
	return heights.max()


func _physics_process(delta: float) -> void:
	for index: int in range(_airborne.size() - 1, -1, -1):
		var piece: Piece = _airborne[index]
		piece.elapsed += delta
		piece.batch.set_instance_transform(piece.index, piece.transform())
		if piece.elapsed >= piece.fall_time + piece.bounce_time:
			_airborne.remove_at(index)
	set_physics_process(not _airborne.is_empty())


func _settle_all() -> void:
	for piece: Piece in _airborne:
		piece.elapsed = piece.fall_time + piece.bounce_time
		piece.batch.set_instance_transform(piece.index, piece.transform())
	_airborne.clear()
	set_physics_process(false)


func _cell_center(cell: int) -> Vector2:
	@warning_ignore("integer_division")
	var row: int = cell / PreparationService.COLUMNS
	var column: int = cell % PreparationService.COLUMNS
	return (Vector2(column + 0.5, row + 0.5) * CELL_SIZE) - PreparationService.LAVASH_SIZE * 0.5


func _piece_size(ingredient: StringName) -> Vector3:
	var size := Vector3(0.052, PIECE_HEIGHT, 0.049)
	match ingredient:
		&"cucumber", &"pickled_cucumber":
			size = Vector3(0.056, 0.011, 0.053)
		&"carrot", &"fries":
			size = Vector3(0.068, 0.015, 0.018)
	return size * Vector3(_rng.randf_range(0.73, 1.0), _rng.randf_range(0.72, 1.0), _rng.randf_range(0.78, 1.0))


func _make_layer(ingredient: StringName, sauce: bool) -> MultiMesh:
	var material := StandardMaterial3D.new()
	PALETTE.tint(material, ingredient)
	material.roughness = 0.22 if sauce else 0.85
	var mesh: Mesh
	if sauce:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh = SpillMark.liquid_stamp(ingredient.hash(), material)
	elif ingredient in [&"cucumber", &"pickled_cucumber"]:
		var slice := CylinderMesh.new()
		slice.top_radius = 0.5
		slice.bottom_radius = 0.5
		slice.height = 1.0
		slice.radial_segments = 10
		mesh = slice
	elif ingredient in [&"chicken", &"beef", &"mystery_filling"]:
		var nugget := SphereMesh.new()
		nugget.radius = 0.5
		nugget.height = 1.0
		nugget.radial_segments = 6
		nugget.rings = 3
		mesh = nugget
	else:
		mesh = BoxMesh.new()
	if mesh is PrimitiveMesh:
		(mesh as PrimitiveMesh).material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = CELL_COUNT if sauce else CELL_COUNT * MAX_PIECES
	batch.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.name = String(ingredient)
	view.multimesh = batch
	add_child(view)
	return batch
