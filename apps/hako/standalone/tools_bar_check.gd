extends SceneTree

# godot --headless --path . --script res://standalone/tools_bar_check.gd
# The bottom bar is ~30px (was 50): its own ToolsPanel / ToolsBarButton
# styles with less vertical padding, icons unchanged; pin buttons too.
# Pressed (through PointerFeel.watch, as the editor does) a button squishes
# by the size rule (~85-92 %, by how many pins share the bar) and springs
# back.
# Reads the user's toolbar.cfg (pins): back up the user files first.

var failures : int = 0


func _initialize() -> void:
	var sidebar : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	root.add_child(sidebar)
	sidebar.size = Vector2(314, 800)
	await process_frame
	# what the editor hands in; pressing Settings opens a panel that needs it
	sidebar.set_region_kind_settings(RegionKindSettings.new())
	PointerFeel.watch(sidebar)
	# a pin to check its button too (writes toolbar.cfg)
	if sidebar.pin_bar._pins.is_empty():
		sidebar.pin_bar._toggle_pin(sidebar.pin_bar._pinnables.values()[0])
	for i : int in 3:
		await process_frame

	var panel : Control = sidebar.find_child("ToolsPanel", true, false)
	# ~30px: 29 with the default font, 30 with a saved bigger UI font
	_expect(panel.size.y >= 28.0 and panel.size.y <= 32.0, "bar is ~30px: %.0f" % panel.size.y)
	var buttons : Array = sidebar.pin_bar.get_children().filter(func(node : Node) -> bool: return node is Button)
	_expect(buttons.size() >= 3, "collapse, settings and a pin: %d buttons" % buttons.size())
	for button : Button in buttons:
		_expect(button.theme_type_variation == &"ToolsBarButton", "%s uses ToolsBarButton" % button.tooltip_text)
	_expect(sidebar.collapse_button.get_theme_font_size("font_size") == ThemeDB.get_project_theme().default_font_size, "icons keep their size")

	# pressed: shrinks by the size rule and springs back
	for button : Button in buttons:
		button.pressed.emit()
		var smallest : float = 1.0
		for i : int in 8:
			await process_frame
			smallest = minf(smallest, button.scale.x)
		await create_timer(PointerFeel.PRESS_SECONDS + 0.1).timeout
		_expect(smallest < 0.99 and smallest >= PointerFeel.press_scale(button.size.x) - 0.001 and button.scale == Vector2.ONE, "%s squishes to %.2f and back" % [button.tooltip_text, smallest])

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
