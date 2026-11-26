class_name FillingView
extends Node3D

# Provisional visual scale. The recipe still uses the exact amount in each cell.
const CELL_COUNT: int = PreparationService.COLUMNS * PreparationService.ROWS
const CELL_SIZE: Vector2 = PreparationService.LAVASH_SIZE / Vector2(PreparationService.COLUMNS, PreparationService.ROWS)
const PIECE_AMOUNT: float = 4.5
const MAX_PIECES: int = 24
const PIECE_SCALE: float = 2.5
const SUPPORT_STEP: float = 0.034
const SUPPORT_COLUMNS: int = 38
const SUPPORT_ROWS: int = 23
const LANDING_CANDIDATES: int = 8
const SHEET_TOP: float = 0.009
const PIECE_HEIGHT: float = 0.032
const SAUCE_HEIGHT: float = 0.0026
const RUNOFF_SECONDS: float = 0.72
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
	var sequence: int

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
	var resting: Transform3D
	var replaces_patch: bool


var _layers: Dictionary[StringName, MultiMesh] = {}
var _snapshot: Dictionary = {}
var _sauce_positions: Dictionary = {}
var _pieces: Dictionary[StringName, Dictionary] = {}
var _airborne: Array[Piece] = []
var _sauce_drops: Dictionary[StringName, Dictionary] = {}
var _runoff_marks: Dictionary[StringName, Dictionary] = {}
var _rng := RandomNumberGenerator.new()
var _support := PackedFloat32Array()
var _solid_top: float = SHEET_TOP
var _next_sequence: int = 0
var settled_top: float = SHEET_TOP
var _mystery_light: OmniLight3D


func _ready() -> void:
	_support.resize(SUPPORT_COLUMNS * SUPPORT_ROWS)
	_support.fill(SHEET_TOP)
	set_physics_process(false)


func sync(state: Dictionary, exposed: bool, pour_from: Vector2) -> void:
	visible = exposed
	var on_board: bool = state.get("location_id") in [&"board_1", &"board_2"]
	if not exposed or not on_board:
		_settle_all()
	if not exposed or not on_board or state.fold_remaining > 0.0 or state.fold_step > 0:
		for sauce: StringName in _sauce_drops:
			for index: int in _sauce_drops[sauce].keys():
				_settle_sauce(sauce, index)
	if not exposed or _snapshot == state.layers:
		return
	var previous: Dictionary = _snapshot
	_snapshot = state.layers
	var pouring: bool = on_board and pour_from.is_finite()
	var pour_cell: int = PreparationService.cell_at(pour_from) if pouring else -1
	var pour_position: Vector2 = (pour_from - Vector2(0.5, 0.5)) * PreparationService.LAVASH_SIZE
	var solids: Array[StringName] = []
	var sauces: Array[StringName] = []
	var counts: Dictionary[StringName, int] = {}
	var solids_changed: bool = false
	for ingredient: StringName in _snapshot:
		var sauce: bool = state.categories[ingredient] == &"sauce"
		if not _layers.has(ingredient):
			_layers[ingredient] = _make_layer(ingredient, sauce)
			if sauce:
				_sauce_drops[ingredient] = {}
				_runoff_marks[ingredient] = {}
		if sauce:
			sauces.append(ingredient)
		else:
			solids.append(ingredient)
			solids_changed = solids_changed or _snapshot[ingredient] != previous.get(ingredient)
		counts[ingredient] = 0
	if solids_changed or solids.size() != _pieces.size():
		_arrange_solids(solids, pouring, pour_position)
	for ingredient: StringName in solids:
		counts[ingredient] = _pieces[ingredient].size()
	settled_top = _solid_top
	for sauce: StringName in sauces:
		var positions: PackedVector2Array = state.sauce_positions[sauce]
		var old_positions: PackedVector2Array = _sauce_positions.get(sauce, PackedVector2Array())
		var batch: MultiMesh = _layers[sauce]
		if positions.size() > batch.instance_count:
			batch.instance_count = maxi(positions.size(), batch.instance_count * 2)
		var applied_index: int = -1
		if pouring and (not previous.has(sauce) or _snapshot[sauce][pour_cell] > previous[sauce][pour_cell]):
			applied_index = positions.find(pour_from)
		for index: int in range(positions.size()):
			_arrange_sauce(sauce, index, positions[index], index == applied_index, index >= old_positions.size())
		counts[sauce] = positions.size()
	_sauce_positions = state.sauce_positions
	for ingredient: StringName in _layers:
		_layers[ingredient].visible_instance_count = counts.get(ingredient, 0)
	_sync_mystery_light()
	set_physics_process(not _airborne.is_empty())


func sauce_landing(uv: Vector2) -> Vector3:
	var flat: Vector2 = (uv - Vector2(0.5, 0.5)) * PreparationService.LAVASH_SIZE
	return Vector3(flat.x, _height_at(flat) + SAUCE_HEIGHT, flat.y)


func _height_at(point: Vector2) -> float:
	return maxf(SHEET_TOP, _support[_support_index(point)])


func _arrange_sauce(sauce: StringName, index: int, uv: Vector2, applied: bool, new_patch: bool) -> void:
	var batch: MultiMesh = _layers[sauce]
	var center: Vector2 = (uv - Vector2(0.5, 0.5)) * PreparationService.LAVASH_SIZE
	var edge: Vector2 = PreparationService.LAVASH_SIZE * 0.5 - center.abs()
	_rng.seed = hash(Vector2i(sauce.hash(), index))
	var width: Vector2 = (CELL_SIZE * _rng.randf_range(0.78, 1.08)).min((2.0 * edge).max(Vector2.ONE * 0.001))
	var size := Vector3(width.x, SAUCE_HEIGHT, width.y)
	var top: float = _height_at(center) + _rng.randf_range(0.0, 0.002)
	var landing := Vector3(center.x, top + SAUCE_HEIGHT / 2.0, center.y)
	settled_top = maxf(settled_top, top + SAUCE_HEIGHT)
	var drop: SauceDrop = _sauce_drops[sauce].get(index)
	if drop == null and applied:
		drop = SauceDrop.new()
		drop.replaces_patch = new_patch
		var mark := SpillMark.new()
		mark.mesh = batch.mesh
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.settled.connect(_settle_sauce.bind(sauce, index), CONNECT_ONE_SHOT)
		add_child(mark)
		mark.launch_liquid(landing, Vector3.ZERO, _rng, size)
		drop.mark = mark
		_sauce_drops[sauce][index] = drop
	var stain: float = 0.64 if top > SHEET_TOP + 0.014 else 1.0
	var resting := Transform3D(Basis.from_scale(size * Vector3(stain, 1.0, stain)), landing)
	if drop != null:
		drop.resting = resting
		# A fresh patch lands with the drop. Further drops spread over the existing sauce.
		drop.mark.retarget(landing if drop.replaces_patch else landing + Vector3.UP * 0.0015)
		if drop.replaces_patch:
			resting.basis = Basis.from_scale(Vector3.ZERO)
	batch.set_instance_transform(index, resting)


func _settle_sauce(sauce: StringName, index: int) -> void:
	var drop: SauceDrop = _sauce_drops[sauce][index]
	_layers[sauce].set_instance_transform(index, drop.resting)
	if visible and drop.mark.is_inside_tree():
		_run_downhill(sauce, index, drop.resting.origin)
	drop.mark.hide()
	drop.mark.set_physics_process(false)
	drop.mark.queue_free()
	_sauce_drops[sauce].erase(index)


func _run_downhill(sauce: StringName, index: int, landing: Vector3) -> void:
	var from := Vector2(landing.x, landing.z)
	var start_height: float = _height_at(from)
	if start_height <= SHEET_TOP + 0.016:
		return
	var edge: Vector2 = PreparationService.LAVASH_SIZE * 0.5 - Vector2.ONE * 0.031
	var target: Vector2 = from
	var score: float = start_height - 0.012
	for distance: float in [0.048, 0.083, 0.121, 0.168]:
		for direction: int in 10:
			var point: Vector2 = (from + Vector2.from_angle(TAU * direction / 10.0) * distance).clamp(-edge, edge)
			var cost: float = _height_at(point) + distance * 0.28
			if cost < score:
				target = point
				score = cost
	if target == from:
		return
	var old: MeshInstance3D = _runoff_marks[sauce].get(index)
	if is_instance_valid(old):
		old.queue_free()
	var flow := MeshInstance3D.new()
	flow.name = "SauceRunoff"
	flow.mesh = _layers[sauce].mesh
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flow.rotation.y = -(target - from).angle()
	add_child(flow)
	_runoff_marks[sauce][index] = flow
	var animate := func(t: float) -> void:
		var point: Vector2 = from.lerp(target, t)
		var height: float = _height_at(point)
		var above: float = _height_at(from.lerp(target, maxf(0.0, t - 0.15)))
		flow.position = Vector3(point.x, lerpf(height, maxf(height, above), 0.38 * (1.0 - t)) + 0.003, point.y)
		flow.scale = Vector3(lerpf(0.049, 0.091, t), SAUCE_HEIGHT, lerpf(0.027, 0.073, t * t))
	animate.call(0.0)
	flow.create_tween().tween_method(animate, 0.0, 1.0, RUNOFF_SECONDS)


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


func _arrange_solids(solids: Array[StringName], pouring: bool, pour_position: Vector2) -> void:
	var targets: Array[Dictionary] = []
	var next_pieces: Dictionary[StringName, Dictionary] = {}
	for ingredient: StringName in solids:
		next_pieces[ingredient] = {}
	for cell: int in CELL_COUNT:
		var remaining: int = MAX_PIECES
		# Mix ingredients in each footprint before adding the next layer.
		for portion: int in MAX_PIECES:
			var before: int = remaining
			for ingredient: StringName in solids:
				var amount: float = _snapshot[ingredient][cell] - portion * PIECE_AMOUNT
				if amount <= 0.0 or remaining == 0:
					continue
				var key := Vector2i(cell, portion)
				var piece: Piece = _pieces.get(ingredient, {}).get(key)
				var fresh: bool = piece == null
				_rng.seed = hash(Vector3i(cell, portion, ingredient.hash()))
				if fresh:
					piece = _new_piece(pouring, portion)
					piece.batch = _layers[ingredient]
				_rng.seed = hash(Vector3i(cell, portion, ingredient.hash()))
				var size: Vector3 = _piece_size(ingredient) * clampf(sqrt(amount / PIECE_AMOUNT), 0.45, 1.0)
				targets.append({"piece": piece, "size": size, "seed": _rng.randi(), "cell": cell, "fresh": fresh})
				piece.index = next_pieces[ingredient].size()
				next_pieces[ingredient][key] = piece
				remaining -= 1
			if remaining == before or remaining == 0:
				break
	# Earlier pieces support newer ones even when the pointer returns to a previous cell.
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.piece.sequence < b.piece.sequence)
	_pieces = next_pieces
	_airborne.clear()
	_support.fill(SHEET_TOP)
	_solid_top = SHEET_TOP
	for target: Dictionary in targets:
		var piece: Piece = target.piece
		_rng.seed = target.seed
		piece.rotation.y = _rng.randf_range(-PI, PI)
		piece.size = target.size
		var radius: Vector2 = _footprint_radius(piece)
		var origin: Vector2 = _cell_center(target.cell)
		var rest: Vector3 = _landing(origin, radius)
		piece.center = rest + Vector3.UP * piece.size.y * 0.5
		if target.fresh:
			piece.start_offset = (pour_position - Vector2(rest.x, rest.z)).limit_length(0.24) if pouring else Vector2.ZERO
		var top: float = rest.y + piece.size.y
		_stamp_support(Vector2(rest.x, rest.z), radius, top)
		_solid_top = maxf(_solid_top, top)
		piece.batch.set_instance_transform(piece.index, piece.transform())
		if piece.elapsed < piece.fall_time + piece.bounce_time:
			_airborne.append(piece)


func _new_piece(pouring: bool, portion: int) -> Piece:
	var piece := Piece.new()
	piece.sequence = _next_sequence
	_next_sequence += 1
	var drop: float = _rng.randf_range(0.25, 0.42)
	piece.fall_time = sqrt(2.0 * drop / GRAVITY)
	piece.bounce_time = 2.0 * piece.fall_time * RESTITUTION
	piece.elapsed = -0.014 * float(portion % 6) if pouring else piece.fall_time + piece.bounce_time
	piece.roll_offset = Vector2.from_angle(_rng.randf_range(-PI, PI)) * _rng.randf_range(0.009, 0.025)
	piece.spin = Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-6.0, 6.0), _rng.randf_range(-5.0, 5.0))
	return piece


func _footprint_radius(piece: Piece) -> Vector2:
	var c: float = absf(cos(piece.rotation.y))
	var s: float = absf(sin(piece.rotation.y))
	var half_size := Vector2(piece.size.x, piece.size.z) * 0.5
	return Vector2(c * half_size.x + s * half_size.y, s * half_size.x + c * half_size.y)


func _landing(origin: Vector2, radius: Vector2) -> Vector3:
	var limit: Vector2 = PreparationService.LAVASH_SIZE * 0.5 - radius
	var best_cost: float = INF
	var best := Vector3.ZERO
	var angle: float = _rng.randf_range(-PI, PI)
	for i: int in LANDING_CANDIDATES:
		var scatter: float = (0.035 + 0.022 * i) * _rng.randf_range(0.75, 1.3)
		var point: Vector2 = (origin + Vector2.from_angle(angle + i * 2.399963) * scatter).clamp(-limit, limit)
		var top: float = _stamp_support(point, radius)
		# Seeking lower nearby spots lets later pieces tumble off the crest as the heap grows.
		var cost: float = top + point.distance_to(origin) * 0.52
		if cost < best_cost:
			best_cost = cost
			best = Vector3(point.x, top, point.y)
	return best


func _support_cell(point: Vector2) -> Vector2i:
	var cell := Vector2i((point + PreparationService.LAVASH_SIZE * 0.5) / SUPPORT_STEP)
	return cell.clamp(Vector2i.ZERO, Vector2i(SUPPORT_COLUMNS - 1, SUPPORT_ROWS - 1))


func _support_index(point: Vector2) -> int:
	var cell: Vector2i = _support_cell(point)
	return cell.y * SUPPORT_COLUMNS + cell.x


func _stamp_support(point: Vector2, radius: Vector2, top: float = -1.0) -> float:
	var from: Vector2i = _support_cell(point - radius * 0.75)
	var to: Vector2i = _support_cell(point + radius * 0.75)
	var support: float = SHEET_TOP
	for row: int in range(from.y, to.y + 1):
		for column: int in range(from.x, to.x + 1):
			var index: int = row * SUPPORT_COLUMNS + column
			if top >= 0.0:
				_support[index] = maxf(_support[index], top)
			support = maxf(support, _support[index])
	return support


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
	return size * PIECE_SCALE * Vector3(_rng.randf_range(0.73, 1.0), _rng.randf_range(0.72, 1.0), _rng.randf_range(0.78, 1.0))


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
