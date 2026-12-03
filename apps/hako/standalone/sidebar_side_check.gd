extends SceneTree

# guard.sh godot --headless --path . --script res://standalone/sidebar_side_check.gd
# Builds the whole editor and writes general.cfg / layout.cfg,
# so run it with the user files backed up.

var failures : int = 0


func _initialize() -> void:
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	# the headless window is tiny, give the editor a real one
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1200, 800)
	await _frames()
	var layout : SplitMemory = editor.layout
	var margin : MarginContainer = editor.sidebar_margin
	var toggle : CheckBox = editor.sidebar.general_panel._toggles["sidebar_right"]
	if editor.sidebar.collapsed:
		editor.sidebar.collapse_button.pressed.emit()
	if toggle.button_pressed:
		toggle.button_pressed = false
	await _settle()
	var width : float = margin.size.x

	toggle.button_pressed = true
	await _frames()
	_expect(layout.get_child(1) == margin, "sidebar is the split's second child")
	_expect(absf(margin.get_global_rect().end.x - layout.get_global_rect().end.x) < 1.0, "sidebar at the right edge")
	_expect(absf(margin.size.x - width) < 1.0, "width kept on the right %.0f vs %.0f" % [margin.size.x, width])
	_expect(margin.get_theme_constant("margin_right") == StandaloneEditor.SIDE_GAP and margin.get_theme_constant("margin_left") == 0, "outer gap on the right")
	_expect(editor.editor_margin.get_theme_constant("margin_left") == StandaloneEditor.SIDE_GAP, "editor keeps a left gap")
	_expect(_saved("general.cfg", "general", "sidebar_right") == true, "setting saved")
	_expect(_saved("layout.cfg", "split", "offset") == layout.split_offset, "converted offset saved")

	var editor_margin : MarginContainer = editor.editor_margin
	editor.sidebar.collapse_button.pressed.emit()
	await _settle()
	_expect(absf(margin.get_global_rect().end.x - layout.get_global_rect().end.x) < 1.0, "collapsed toolbar bottom-right")
	_expect(absf(margin.size.x - width) < 1.0, "collapsed toolbar keeps the width")
	_expect(editor_margin.get_theme_constant("margin_right") == StandaloneEditor.SIDE_GAP and editor_margin.get_theme_constant("margin_left") == StandaloneEditor.SIDE_GAP, "editor gaps on both sides")

	toggle.button_pressed = false
	await _frames()
	_expect(absf(margin.global_position.x - layout.global_position.x) < 1.0, "switched while collapsed: toolbar bottom-left")
	_expect(editor_margin.get_theme_constant("margin_left") == StandaloneEditor.SIDE_GAP and editor_margin.get_theme_constant("margin_right") == 0, "editor gap moved left")

	toggle.button_pressed = true
	await _frames()
	editor.sidebar.collapse_button.pressed.emit()
	await _settle()
	_expect(layout.get_child(1) == margin, "expanded on the right after switching while collapsed")
	_expect(absf(margin.size.x - width) < 1.0, "width kept after collapsed switches %.0f vs %.0f" % [margin.size.x, width])
	_expect(editor_margin.get_theme_constant("margin_right") == 0 and editor_margin.get_theme_constant("margin_left") == StandaloneEditor.SIDE_GAP, "only the left gap left")

	toggle.button_pressed = false
	await _frames()
	_expect(layout.get_child(0) == margin, "sidebar back on the left")
	_expect(absf(margin.size.x - width) < 1.0, "width kept on the left %.0f vs %.0f" % [margin.size.x, width])
	_expect(margin.get_theme_constant("margin_left") == StandaloneEditor.SIDE_GAP, "outer gap on the left")

	print("FAILURES: %d" % failures)
	quit()


# collapse / expand slide before they settle
func _settle() -> void:
	await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS + 0.1).timeout
	await _frames()


func _frames() -> void:
	for i : int in 3:
		await process_frame


func _saved(file : String, section : String, key : String) -> Variant:
	var config : ConfigFile = ConfigFile.new()
	config.load("user://" + file)
	return config.get_value(section, key, null)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
