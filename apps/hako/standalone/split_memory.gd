class_name SplitMemory
extends SplitContainer

# A split (side by side or one above the other) that remembers where it
# was dragged, under its own section of layout.cfg.

# constants
const SETTINGS_PATH : String = "user://layout.cfg"

# @export variables
@export var section : String = "split"

# overridden built-in virtual methods:

func _ready() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	split_offset = config.get_value(section, "offset", split_offset)
	drag_ended.connect(save)


# regular methods

func save() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(section, "offset", split_offset)
	config.save(SETTINGS_PATH)
