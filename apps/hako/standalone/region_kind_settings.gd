class_name RegionKindSettings
extends RefCounted

# constants
const SETTINGS_PATH : String = "user://region_kinds.cfg"
const DISABLED_KEY : String = "disabled"

# regular variables
var _config : ConfigFile = ConfigFile.new()

# regular methods

func load() -> void:
	_config = ConfigFile.new()
	_config.load(SETTINGS_PATH)


func save() -> void:
	_config.save(SETTINGS_PATH)


func extensions() -> Array[String]:
	var names : Array[String] = []
	names.assign(_config.get_sections())
	return names


func get_disabled(extension : String) -> Array[String]:
	var names : Array[String] = []
	names.assign(_config.get_value(extension, DISABLED_KEY, []))
	return names


func set_disabled(extension : String, names : Array[String]) -> void:
	_config.set_value(extension, DISABLED_KEY, names)
