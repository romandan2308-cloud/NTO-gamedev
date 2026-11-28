extends Node3D

@export var show_ingredient_labels: bool = true

var _food_trays: Dictionary[StringName, MultiMesh] = {}
var _starting_amounts: Dictionary[StringName, float] = {}


func _ready() -> void:
	var art := KitchenArtSample.new()
	art.name = "ArtSample"
	add_child(art)
	art.configure($Kitchen)
	_food_trays = KitchenArtFinish.apply($Kitchen)
	if not show_ingredient_labels:
		for label: Label3D in $Kitchen/Stations.find_children("Label", "Label3D"):
			if label.is_in_group(&"ingredient_label"):
				label.hide()
	$Kitchen/WinterStreet.configure_sky($WorldEnvironment)
	for light: Light3D in find_children("*", "Light3D", true, false):
		if not $Kitchen/WinterStreet.is_ancestor_of(light):
			light.light_cull_mask = 1


func bind_inventory(inventory: InventoryService) -> void:
	for id: StringName in _food_trays:
		var stock: Dictionary = inventory.stock(id)
		if stock.has("remaining"):
			_starting_amounts[id] = stock.remaining
			_update_tray(id, stock.remaining)
	inventory.stock_changed.connect(_update_tray)


func _update_tray(id: StringName, remaining: float) -> void:
	if not _starting_amounts.has(id):
		return
	var starting: float = _starting_amounts[id]
	var fraction: float = clampf(remaining / starting, 0.0, 1.0) if starting > 0.0 else 0.0
	var tray: MultiMesh = _food_trays[id]
	tray.visible_instance_count = ceili(fraction * tray.instance_count)
