class_name KeybindSettings
extends RefCounted

# constants
const SETTINGS_PATH : String = "user://keybinds.cfg"
const SECTION : String = "keybinds"
const UNBOUND : String = "Unbound"
const ACTIONS : Dictionary[String, String] = {
	"new_document": "New",
	"open_file": "Open",
	"save": "Save",
	"save_as": "Save as",
	"file_cut": "Cut file",
	"file_copy": "Copy file",
	"file_paste": "Paste file",
	"file_duplicate": "Duplicate file",
	"file_rename": "Rename file",
	"file_delete": "Delete file",
	"print": "Print",
	"close_document": "Close",
	"next_project": "Next project",
	"previous_project": "Previous project",
	"find": "Find & Replace",
	"go_to_line": "Go to line",
	"zoom_in": "Zoom in",
	"zoom_out": "Zoom out",
	"zoom_reset": "Zoom reset",
	"toggle_indent": "Tabs / spaces",
	"auto_indent": "Auto-indent",
	"fold_all": "Fold all",
	"unfold_all": "Unfold all",
	"strip_trailing": "Strip trailing spaces",
	"open_settings": "Settings",
	"toggle_sidebar": "Toggle sidebar",
	"toggle_fullscreen": "Fullscreen",
}
# Main key -> its numpad twin. A bound main key also works from the numpad.
const NUMPAD_TWINS : Dictionary[int, int] = {
	KEY_0: KEY_KP_0, KEY_1: KEY_KP_1, KEY_2: KEY_KP_2, KEY_3: KEY_KP_3, KEY_4: KEY_KP_4,
	KEY_5: KEY_KP_5, KEY_6: KEY_KP_6, KEY_7: KEY_KP_7, KEY_8: KEY_KP_8, KEY_9: KEY_KP_9,
	KEY_PLUS: KEY_KP_ADD, KEY_MINUS: KEY_KP_SUBTRACT, KEY_ASTERISK: KEY_KP_MULTIPLY,
	KEY_SLASH: KEY_KP_DIVIDE, KEY_PERIOD: KEY_KP_PERIOD, KEY_ENTER: KEY_KP_ENTER,
}

# regular variables
var _config : ConfigFile = ConfigFile.new()

# static methods

# For a menu item: shows the action's current keys, rebinding included.
static func shortcut_for(action : String) -> Shortcut:
	var event : InputEventAction = InputEventAction.new()
	event.action = action
	var shortcut : Shortcut = Shortcut.new()
	shortcut.events = [event]
	return shortcut


# Numpad keys count as their main key, so binding numpad 5 stores 5.
static func code_of(event : InputEventKey) -> int:
	var code : int = event.get_keycode_with_modifiers()
	var main : Variant = NUMPAD_TWINS.find_key(code & KEY_CODE_MASK)
	if main == null:
		return code
	return (code & ~KEY_CODE_MASK) | main


# regular methods

func load() -> void:
	_config = ConfigFile.new()
	_config.load(SETTINGS_PATH)
	for action : String in ACTIONS:
		_apply(action)


func keys_text(action : String) -> String:
	var texts : PackedStringArray = []
	for event : InputEvent in InputMap.action_get_events(action):
		if not _is_twin(event):
			texts.append(event.as_text())
	return ", ".join(texts) if not texts.is_empty() else UNBOUND


func user_of(code : int, except : String) -> String:
	for action : StringName in InputMap.get_actions():
		if action == except:
			continue
		for event : InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey and code_of(event) == code:
				return ACTIONS.get(action, action)
	return ""


func bind(action : String, code : int) -> void:
	if code in _default_codes(action):
		reset(action)
		return
	_config.set_value(SECTION, action, code)
	_config.save(SETTINGS_PATH)
	_apply(action)


func reset(action : String) -> void:
	if _config.has_section_key(SECTION, action):
		_config.erase_section_key(SECTION, action)
		_config.save(SETTINGS_PATH)
	_apply(action)


# private methods

func _apply(action : String) -> void:
	InputMap.action_erase_events(action)
	var events : Array = [_event_from(_config.get_value(SECTION, action))] if _config.has_section_key(SECTION, action) else _defaults(action)
	for event : InputEvent in events:
		InputMap.action_add_event(action, event)
		if event is InputEventKey and event.keycode in NUMPAD_TWINS:
			InputMap.action_add_event(action, _twin_of(event))


func _defaults(action : String) -> Array:
	return ProjectSettings.get_setting("input/" + action).events


func _default_codes(action : String) -> Array[int]:
	var codes : Array[int] = []
	for event : InputEvent in _defaults(action):
		codes.append(code_of(event))
	return codes


func _twin_of(event : InputEventKey) -> InputEventKey:
	var twin : InputEventKey = event.duplicate()
	twin.keycode = NUMPAD_TWINS[event.keycode]
	return twin


func _is_twin(event : InputEvent) -> bool:
	return event is InputEventKey and event.keycode in NUMPAD_TWINS.values()


func _event_from(code : int) -> InputEventKey:
	var event : InputEventKey = InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.ctrl_pressed = code & KEY_MASK_CTRL != 0
	event.shift_pressed = code & KEY_MASK_SHIFT != 0
	event.alt_pressed = code & KEY_MASK_ALT != 0
	event.meta_pressed = code & KEY_MASK_META != 0
	return event
