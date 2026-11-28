class_name SoundSettings
extends RefCounted
const PATH: String = "user://sound.cfg"

static func load_volume(path: String = PATH) -> float:
	var config := ConfigFile.new()
	if config.load(path) != OK: return 0.7
	var value: Variant = config.get_value("audio", "volume", 0.7)
	if not (value is float or value is int) or not is_finite(float(value)): return 0.7
	return clampf(float(value), 0.0, 1.0)

static func save_volume(volume: float, path: String = PATH) -> Error:
	if not is_finite(volume): return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	config.set_value("audio", "volume", clampf(volume, 0.0, 1.0))
	return config.save(path)

static func apply(volume: float) -> void:
	AudioServer.set_bus_mute(0, volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
