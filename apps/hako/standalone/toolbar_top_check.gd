extends SceneTree

# godot --headless --path . --script res://standalone/toolbar_top_check.gd
# "Toolbar on top": the bar moves above the file name; collapsed it floats
# in the top corner and the code starts under it (halfway through the slide
# too). Off again: back at the bottom, the code ending above the bar
# instead. A bar growing while collapsed (a wrapped pin row) grows the gap.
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
	var sidebar : Sidebar = editor.sidebar
	var layout : Control = editor.layout
	var margin : MarginContainer = editor.sidebar_margin
	var editor_margin : MarginContainer = editor.editor_margin
	var toggle : CheckBox = sidebar.general_panel._toggles["toolbar_top"]
	if sidebar.collapsed:
		sidebar.collapse_button.pressed.emit()
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = false
	toggle.button_pressed = false
	await _settle()
	_expect(sidebar.get_child(-1) == sidebar.tools_panel, "off: the bar is at the bottom")

	toggle.button_pressed = true
	await _frames()
	_expect(sidebar.get_child(0) == sidebar.tools_panel, "on: the bar is above the file name")
	_expect(_saved("general.cfg", "general", "toolbar_top") == true, "setting saved")
	_expect(editor_margin.get_theme_constant("margin_top") == StandaloneEditor.SIDE_GAP, "expanded: the editor's usual top gap")

	# collapsing: the code moves down as the bar comes over it
	sidebar.collapse_button.pressed.emit()
	await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS / 2.0).timeout
	var bar : float = editor._collapsed_bar_height()
	var mid_top : int = editor_margin.get_theme_constant("margin_top")
	_expect(mid_top > StandaloneEditor.SIDE_GAP and mid_top < bar, "halfway the code moves down: %d (to %.0f)" % [mid_top, bar])
	await _settle()
	_expect(absf(margin.global_position.y - layout.global_position.y) < 1.0 and absf(margin.global_position.x - layout.global_position.x) < 1.0, "collapsed: the bar floats top-left")
	_expect(editor_margin.get_theme_constant("margin_top") == roundi(bar) and editor_margin.get_global_rect().position.y + bar >= margin.get_global_rect().end.y - 1.0, "the code starts under the bar: gap %d, bar ends %.0f" % [editor_margin.get_theme_constant("margin_top"), margin.get_global_rect().end.y])

	# off while collapsed: bottom corner, top gap back
	toggle.button_pressed = false
	await _frames()
	_expect(absf(margin.get_global_rect().end.y - layout.get_global_rect().end.y) < 1.0, "off while collapsed: the bar at the bottom")
	_expect(editor_margin.get_theme_constant("margin_top") == StandaloneEditor.SIDE_GAP and sidebar.get_child(-1) == sidebar.tools_panel, "top gap back, bar last")
	_expect(editor_margin.get_theme_constant("margin_bottom") == roundi(bar) and editor_margin.get_global_rect().end.y - bar <= margin.get_global_rect().position.y + 1.0, "the code ends above the bar: gap %d" % editor_margin.get_theme_constant("margin_bottom"))

	# the bar grows while collapsed (a second row of pins): the gap follows
	sidebar.tools_panel.custom_minimum_size.y = 70.0
	await _frames()
	_expect(editor_margin.get_theme_constant("margin_bottom") == roundi(editor._collapsed_bar_height()) and editor._collapsed_bar_height() > bar, "a taller bar grows the gap: %d" % editor_margin.get_theme_constant("margin_bottom"))
	sidebar.tools_panel.custom_minimum_size.y = 0.0
	await _frames()

	sidebar.collapse_button.pressed.emit()
	await _settle()
	_expect(editor_margin.get_theme_constant("margin_bottom") == StandaloneEditor.SIDE_GAP and editor_margin.get_theme_constant("margin_top") == StandaloneEditor.SIDE_GAP, "expanded: both gaps back to 8px")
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
