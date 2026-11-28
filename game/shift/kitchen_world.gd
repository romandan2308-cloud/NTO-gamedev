extends Node3D


func _ready() -> void:
	var art := KitchenArtSample.new()
	art.name = "ArtSample"
	add_child(art)
	art.configure($Kitchen)
	KitchenArtFinish.apply($Kitchen)
	$Kitchen/WinterStreet.configure_sky($WorldEnvironment)
	for light: Light3D in find_children("*", "Light3D", true, false):
		if not $Kitchen/WinterStreet.is_ancestor_of(light):
			light.light_cull_mask = 1
