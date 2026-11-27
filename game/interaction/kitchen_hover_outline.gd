class_name KitchenHoverOutline
extends ColorRect

const OUTLINE_SHADER: Shader = preload("res://assets/materials/kitchen_hover_outline.gdshader")
const HINT_OFFSET := Vector2(10, 18)
const VIEWPORT_PADDING: float = 6.0

var _interaction: InteractionController
var _rig: KitchenCameraRig
var _mask := SubViewport.new()
var _mask_camera := Camera3D.new()
var _mask_material := StandardMaterial3D.new()
var _target: KitchenFocusArea
var _proxies: Dictionary[GeometryInstance3D, GeometryInstance3D] = {}
var _pointer := Vector2.INF
var _hint := Label.new()


func configure(interaction: InteractionController, rig: KitchenCameraRig) -> void:
	_interaction = interaction
	_rig = rig

	hide()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hint.name = "ZoomHint"
	_hint.text = "Приблизить"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(1.0, 0.97, 0.91))
	_hint.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.1, 0.92))
	_hint.add_theme_constant_override("outline_size", 3)
	add_child(_hint)

	_mask.own_world_3d = true
	_mask.transparent_bg = true
	_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mask.handle_input_locally = false
	add_child(_mask)
	_mask.add_child(_mask_camera)
	_mask_camera.current = true

	_mask_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mask_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("silhouette", _mask.get_texture())
	material = outline

	var viewport: Viewport = get_viewport()
	viewport.size_changed.connect(_resize_mask)
	get_window().mouse_exited.connect(_clear_pointer)
	get_window().focus_exited.connect(_clear_pointer)
	_resize_mask()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer = event.position


func _physics_process(_delta: float) -> void:
	if _rig == null:
		return
	var viewport: Viewport = get_viewport()
	var target: KitchenFocusArea
	if viewport.get_visible_rect().has_point(_pointer) and viewport.gui_get_hovered_control() == null:
		target = _interaction.camera_hover_target(_pointer, _rig)
	if target != _target or (target == null and not _proxies.is_empty()):
		_set_target(target)


func _process(_delta: float) -> void:
	if not visible:
		return
	_position_hint()
	var camera: Camera3D = _rig.camera
	_mask_camera.global_transform = camera.global_transform
	_mask_camera.keep_aspect = camera.keep_aspect
	_mask_camera.set_perspective(camera.fov, camera.near, camera.far)
	for source in _proxies:
		var proxy: GeometryInstance3D = _proxies[source]
		proxy.visible = is_instance_valid(source) and source.is_visible_in_tree()
		if proxy.visible:
			proxy.global_transform = source.global_transform


func _position_hint() -> void:
	var bounds: Rect2 = get_viewport_rect().grow(-VIEWPORT_PADDING)
	var hint_size: Vector2 = _hint.get_combined_minimum_size()
	var point: Vector2 = _pointer + HINT_OFFSET
	if point.y + hint_size.y > bounds.end.y:
		point.y = _pointer.y - hint_size.y - HINT_OFFSET.y * 0.5
	_hint.position = point.clamp(bounds.position, (bounds.end - hint_size).max(bounds.position)).round()


func _set_target(target: KitchenFocusArea) -> void:
	for proxy: GeometryInstance3D in _proxies.values():
		_mask.remove_child(proxy)
		proxy.queue_free()
	_proxies.clear()
	_target = target
	if is_instance_valid(target):
		var model: Node3D = target
		if target.get_parent() is DraftView:
			model = target.get_parent() as Node3D
		for node: Node in model.find_children("*", "GeometryInstance3D", true, false):
			_add_proxy(node as GeometryInstance3D)
	visible = not _proxies.is_empty()
	_mask.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	_process(0.0)


func _add_proxy(source: GeometryInstance3D) -> void:
	var proxy: GeometryInstance3D
	if source is MeshInstance3D and source.mesh != null:
		var mesh := MeshInstance3D.new()
		mesh.mesh = source.mesh
		proxy = mesh
	elif source is MultiMeshInstance3D and source.multimesh != null:
		var instances := MultiMeshInstance3D.new()
		instances.multimesh = source.multimesh
		proxy = instances
	else:
		return
	proxy.material_override = _mask_material
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mask.add_child(proxy)
	_proxies[source] = proxy


func _clear_pointer() -> void:
	_pointer = Vector2.INF
	_set_target(null)


func _resize_mask() -> void:
	# Повторяем пропорции игровой камеры, в том числе при растяжении Canvas Items.
	_mask.size = Vector2i(get_viewport().get_visible_rect().size * get_viewport().get_stretch_transform().get_scale()).max(Vector2i(2, 2))
