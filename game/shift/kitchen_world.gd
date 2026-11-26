extends Node3D


func _ready() -> void:
	var art := KitchenArtSample.new()
	#fhb
	art.name = "ArtSample"
	add_child(art)
	art.configure($Kitchen)
	KitchenArtFinish.apply($Kitchen, art)
