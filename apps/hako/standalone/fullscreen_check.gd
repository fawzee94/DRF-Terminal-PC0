extends SceneTree

# godot --headless --path . --script res://standalone/fullscreen_check.gd
# F11 is bound to toggle_fullscreen and listed in Keybinds.

var failures : int = 0


func _initialize() -> void:
	var f11 : InputEventKey = InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	_expect(f11.is_action_pressed("toggle_fullscreen", false, true), "F11 not toggle_fullscreen")
	_expect(KeybindSettings.ACTIONS.get("toggle_fullscreen") == "Fullscreen", "not in Keybinds")
	var keybinds : KeybindSettings = KeybindSettings.new()
	_expect(keybinds.keys_text("toggle_fullscreen") == "F11", "shown as %s" % keybinds.keys_text("toggle_fullscreen"))
	_expect(keybinds.user_of(KEY_F11, "toggle_fullscreen") == "", "F11 also used by %s" % keybinds.user_of(KEY_F11, "toggle_fullscreen"))

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
