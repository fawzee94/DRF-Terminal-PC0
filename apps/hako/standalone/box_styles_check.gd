extends SceneTree

# godot --headless --path . --script res://standalone/box_styles_check.gd
# Writes user://box_styles.cfg, so it backs up and restores the real one.

var failures : int = 0


func _initialize() -> void:
	var backup : String = _backup()
	var theme : Theme = ThemeDB.get_project_theme()
	var indent : StyleBoxFlat = theme.get_stylebox("indent", "Boxes")
	# a double corner to test the ratio, in memory only (the theme is never saved)
	indent.set_corner_radius_all(4)
	indent.corner_radius_bottom_right = 8
	var styles : BoxStyles = BoxStyles.new()
	var comment : StyleBoxFlat = theme.get_stylebox("comment", "Boxes")
	var original_alpha : float = indent.border_color.a

	_expect(styles.kinds() == ["pragma", "comment", "brace", "indent"], "kinds %s" % [styles.kinds()])
	_expect(styles.current("indent", BoxStyles.CORNERS) == 4, "indent corners default")
	_expect(styles.current("indent", BoxStyles.BORDER).a == 1.0, "picker colour is opaque")

	styles.set_value("indent", BoxStyles.BORDER, Color.RED)
	_expect(indent.border_color == Color(1, 0, 0, original_alpha), "border keeps alpha: %s" % indent.border_color)
	_expect(theme.get_stylebox("brace", "Boxes").border_color != indent.border_color, "brace untouched")

	styles.set_value("indent", BoxStyles.CORNERS, 6)
	_expect(indent.corner_radius_top_left == 6 and indent.corner_radius_bottom_right == 12, "indent corners keep the double one")
	styles.set_value("comment", BoxStyles.CORNERS, 6)
	_expect(comment.corner_radius_bottom_right == 6, "comment corners even")

	# alphas: percent, a colour pick keeps them
	_expect(is_equal_approx(styles.current("indent", BoxStyles.BORDER_ALPHA), original_alpha * 100), "border alpha default %s" % styles.current("indent", BoxStyles.BORDER_ALPHA))
	styles.set_value("indent", BoxStyles.FILL_ALPHA, 5.0)
	styles.set_value("indent", BoxStyles.BORDER_ALPHA, 40.0)
	_expect(is_equal_approx(indent.bg_color.a, 0.05) and is_equal_approx(indent.border_color.a, 0.4), "alphas set: %s %s" % [indent.bg_color, indent.border_color])
	styles.set_value("indent", BoxStyles.FILL, Color.BLUE)
	_expect(indent.bg_color.is_equal_approx(Color(Color.BLUE, 0.05)), "fill pick keeps the alpha: %s" % indent.bg_color)
	styles.set_value("indent", BoxStyles.BORDER, Color.RED)
	_expect(indent.border_color.is_equal_approx(Color(Color.RED, 0.4)), "border pick keeps the alpha: %s" % indent.border_color)
	indent.bg_color.a = 1.0
	BoxStyles.new().load_saved()
	_expect(is_equal_approx(indent.bg_color.a, 0.05), "fill alpha reloaded")
	styles.reset("indent", BoxStyles.FILL_ALPHA)
	styles.reset("indent", BoxStyles.BORDER_ALPHA)
	_expect(is_equal_approx(indent.border_color.a, original_alpha), "border alpha reset")

	# saved values come back on load
	indent.border_color = Color(1, 1, 1, original_alpha)
	BoxStyles.new().load_saved()
	_expect(indent.border_color == Color(1, 0, 0, original_alpha), "load_saved reapplies")

	styles.reset("indent", BoxStyles.CORNERS)
	_expect(indent.corner_radius_top_left == 4 and indent.corner_radius_bottom_right == 8, "reset one value")
	_expect(styles.current("indent", BoxStyles.BORDER) == Color.RED, "reset leaves the rest")

	# Include header: a meta on the stylebox, no row for comments
	_expect(BoxStyles.HEADER in styles.ids("indent") and not BoxStyles.HEADER in styles.ids("comment"), "header rows %s" % [styles.ids("comment")])
	_expect(styles.current("indent", BoxStyles.HEADER) == false, "include header off by default")
	styles.set_value("indent", BoxStyles.HEADER, true)
	_expect(indent.get_meta(BoxRenderer.HEADER_META, false), "include header on the stylebox")
	indent.remove_meta(BoxRenderer.HEADER_META)
	BoxStyles.new().load_saved()
	_expect(indent.get_meta(BoxRenderer.HEADER_META, false), "include header reloaded")
	styles.reset("indent", BoxStyles.HEADER)
	_expect(not indent.get_meta(BoxRenderer.HEADER_META, false), "include header reset")

	styles.set_value("brace", BoxStyles.SYNTAX, true)
	_expect(theme.get_stylebox("brace", "Boxes").get_meta(BoxRenderer.SYNTAX_BORDER_META, false), "syntax flag on the stylebox")
	styles.reset("brace", BoxStyles.SYNTAX)
	_expect(not theme.get_stylebox("brace", "Boxes").get_meta(BoxRenderer.SYNTAX_BORDER_META, false), "syntax flag reset")

	var caret_alpha : float = theme.get_color(BoxRenderer.CARET_FILL, "Boxes").a
	_expect(styles.has_caret(), "theme has a caret fill")
	styles.set_value(BoxStyles.CARET, BoxStyles.FILL, Color.ORANGE)
	_expect(theme.get_color(BoxRenderer.CARET_FILL, "Boxes") == Color(Color.ORANGE, caret_alpha), "caret fill keeps alpha")
	theme.set_color(BoxRenderer.CARET_FILL, "Boxes", Color.WHITE)
	BoxStyles.new().load_saved()
	_expect(Color(theme.get_color(BoxRenderer.CARET_FILL, "Boxes"), 1.0) == Color.ORANGE, "caret fill reloaded")
	_expect(is_equal_approx(styles.current(BoxStyles.CARET, BoxStyles.FILL_ALPHA), caret_alpha * 100), "caret fill alpha default")
	styles.set_value(BoxStyles.CARET, BoxStyles.FILL_ALPHA, 12.5)
	_expect(is_equal_approx(theme.get_color(BoxRenderer.CARET_FILL, "Boxes").a, 0.125), "caret fill alpha set")
	styles.set_value(BoxStyles.CARET, BoxStyles.FILL, Color.YELLOW)
	_expect(theme.get_color(BoxRenderer.CARET_FILL, "Boxes").is_equal_approx(Color(Color.YELLOW, 0.125)), "caret fill pick keeps the alpha")
	theme.set_color(BoxRenderer.CARET_FILL, "Boxes", Color.WHITE)
	BoxStyles.new().load_saved()
	_expect(theme.get_color(BoxRenderer.CARET_FILL, "Boxes").is_equal_approx(Color(Color.YELLOW, 0.125)), "caret fill alpha reloaded")
	styles.reset(BoxStyles.CARET, BoxStyles.FILL_ALPHA)
	_expect(is_equal_approx(theme.get_color(BoxRenderer.CARET_FILL, "Boxes").a, caret_alpha), "caret fill alpha reset")

	# the caret box's border alpha: percent, a theme constant set in memory
	var renderer : BoxRenderer = BoxRenderer.new()
	root.add_child(renderer)
	_expect(styles.current(BoxStyles.CARET, BoxStyles.BORDER_ALPHA) == BoxRenderer.CARET_BORDER_ALPHA_FALLBACK, "caret border alpha default %s" % styles.current(BoxStyles.CARET, BoxStyles.BORDER_ALPHA))
	styles.set_value(BoxStyles.CARET, BoxStyles.BORDER_ALPHA, 50)
	# controls cache theme values until the theme change reaches them
	await process_frame
	_expect(is_equal_approx(renderer._caret_border_alpha(), 0.5), "renderer uses the caret border alpha: %s" % renderer._caret_border_alpha())
	theme.set_constant(BoxRenderer.CARET_BORDER_ALPHA, "Boxes", 100)
	BoxStyles.new().load_saved()
	_expect(theme.get_constant(BoxRenderer.CARET_BORDER_ALPHA, "Boxes") == 50, "caret border alpha reloaded")
	styles.reset(BoxStyles.CARET, BoxStyles.BORDER_ALPHA)
	await process_frame
	_expect(is_equal_approx(renderer._caret_border_alpha(), 0.8), "caret border alpha reset")
	styles.set_value(BoxStyles.CARET, BoxStyles.BORDER_ALPHA, 30)

	styles.reset_all()
	_expect(theme.get_color(BoxRenderer.CARET_FILL, "Boxes").is_equal_approx(Color(styles.default(BoxStyles.CARET, BoxStyles.FILL), caret_alpha)), "reset all resets the caret fill and its alpha")
	_expect(theme.get_constant(BoxRenderer.CARET_BORDER_ALPHA, "Boxes") == BoxRenderer.CARET_BORDER_ALPHA_FALLBACK, "reset all resets the caret border alpha")
	_expect(indent.border_color.is_equal_approx(Color(styles.default("indent", BoxStyles.BORDER), original_alpha)), "reset all")
	_expect(comment.corner_radius_top_left == 4, "reset all corners")

	await _check_panel(styles)
	await _check_kind_titles()

	_restore(backup)
	print("FAILURES: %d" % failures)
	quit()


# the panel: one filter row per kind, a picker edits the theme, open boxes redraw
func _check_panel(styles : BoxStyles) -> void:
	var panel : BoxStylesPanel = BoxStylesPanel.new()
	panel.styles = styles
	panel.sidebar = Control.new()
	root.add_child(panel.sidebar)
	root.add_child(panel)

	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(400, 200)
	code_edit.line_folding = true
	code_edit.text = "func a():\n\tpass\n"
	root.add_child(code_edit)
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	await process_frame
	await process_frame
	var draws : Array[int] = [0]
	attachment.editor_renderer[code_edit].draw.connect(func(): draws[0] += 1)

	var blocks : Array[Node] = panel.get_tree().get_nodes_in_group(SettingsView.ROW_GROUP)
	_expect(blocks.size() == 5, "%d filter rows" % blocks.size())
	var picker : ColorPickerButton = panel._inputs["brace/fill"]
	picker.color_changed.emit(Color.GREEN)
	var brace : StyleBoxFlat = ThemeDB.get_project_theme().get_stylebox("brace", "Boxes")
	_expect(Color(brace.bg_color, 1.0) == Color.GREEN, "picker sets the fill")
	await process_frame
	_expect(draws[0] > 0, "boxes redraw after a change")

	draws[0] = 0
	panel._inputs["caret/fill"].color_changed.emit(Color.RED)
	await process_frame
	_expect(draws[0] > 0, "boxes redraw after a caret fill change")
	panel._on_reset(BoxStyles.CARET, BoxStyles.FILL)
	_expect(panel._inputs["caret/fill"].color == styles.default(BoxStyles.CARET, BoxStyles.FILL), "caret reset shows the default")
	var caret_fill_alpha : SpinBox = panel._inputs.get("caret/fill_alpha")
	_expect(caret_fill_alpha != null and caret_fill_alpha.step == 0.1, "caret block has a Fill alpha row in tenths")
	var alpha_box : SpinBox = panel._inputs.get("caret/border_alpha")
	_expect(alpha_box != null and alpha_box.step == 1.0, "caret Border alpha stays whole")
	_expect(alpha_box != null and alpha_box.value == BoxRenderer.CARET_BORDER_ALPHA_FALLBACK, "caret block has a Border alpha row")
	if alpha_box:
		alpha_box.value = 60
		_expect(ThemeDB.get_project_theme().get_constant(BoxRenderer.CARET_BORDER_ALPHA, "Boxes") == 60, "Border alpha row sets it")
		panel._on_reset_all()
		_expect(alpha_box.value == BoxRenderer.CARET_BORDER_ALPHA_FALLBACK, "reset all shows the default border alpha")

	panel._on_reset("brace", BoxStyles.FILL)
	_expect(picker.color == styles.default("brace", BoxStyles.FILL), "reset shows the default")
	var spin_box : SpinBox = panel._inputs["pragma/corners"]
	spin_box.value = 9
	_expect(ThemeDB.get_project_theme().get_stylebox("pragma", "Boxes").corner_radius_top_left == 9, "spin box sets corners")
	var fill_alpha_box : SpinBox = panel._inputs["pragma/fill_alpha"]
	fill_alpha_box.value = 2.5
	_expect(is_equal_approx(ThemeDB.get_project_theme().get_stylebox("pragma", "Boxes").bg_color.a, 0.025), "Fill alpha row takes tenths")
	var syntax_box : CheckBox = panel._inputs["indent/syntax"]
	syntax_box.button_pressed = true
	_expect(panel._inputs["indent/border"].disabled, "syntax tick greys out the Border picker")
	_expect(styles.current("indent", BoxStyles.SYNTAX) == true, "syntax tick saved")
	_expect(not "comment/header" in panel._inputs, "no Include header tick for comments")
	var header_box : CheckBox = panel._inputs["brace/header"]
	draws[0] = 0
	header_box.button_pressed = true
	_expect(ThemeDB.get_project_theme().get_stylebox("brace", "Boxes").get_meta(BoxRenderer.HEADER_META, false), "Include header tick sets it")
	await process_frame
	_expect(draws[0] > 0, "boxes redraw after Include header")
	panel._on_reset_all()
	_expect(not header_box.button_pressed, "reset all unticks Include header")
	_expect(spin_box.value == 4, "reset all shows defaults")
	_expect(is_equal_approx(fill_alpha_box.value, 0.8), "reset all shows the fill alpha: %s" % fill_alpha_box.value)
	_expect(not syntax_box.button_pressed and not panel._inputs["indent/border"].disabled, "reset all unticks syntax")


# in the Boxes settings each kind's tick heads its colour block
func _check_kind_titles() -> void:
	var panel : RegionKindsPanel = RegionKindsPanel.new()
	var extension_button : OptionButton = OptionButton.new()
	extension_button.name = "ExtensionButton"
	panel.add_child(extension_button)
	extension_button.owner = panel
	extension_button.unique_name_in_owner = true
	panel.settings = RegionKindSettings.new()
	root.add_child(panel)
	await process_frame
	panel.open("/tmp/a.gd", ["/tmp/a.gd"])

	var blocks : Array[Node] = panel.get_tree().get_nodes_in_group(SettingsView.ROW_GROUP).filter(func(node): return panel.is_ancestor_of(node) and node.name != "CaretBlock")
	_expect(blocks.size() == 4, "%d kind blocks" % blocks.size())
	for block : Node in blocks:
		var title : Node = block.get_child(0)
		_expect(title is CheckBox and title.button_pressed and not title.disabled, "block title is a ticked checkbox")
		_expect(title is CheckBox and title.tooltip_text.contains(".gd"), "tooltip names the extension: %s" % title.tooltip_text)


func _backup() -> String:
	if not FileAccess.file_exists(BoxStyles.SETTINGS_PATH):
		return ""
	return FileAccess.get_file_as_string(BoxStyles.SETTINGS_PATH)


func _restore(backup : String) -> void:
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BoxStyles.SETTINGS_PATH))
	else:
		FileAccess.open(BoxStyles.SETTINGS_PATH, FileAccess.WRITE).store_string(backup)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
