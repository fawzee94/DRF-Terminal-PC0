extends SceneTree

# godot --headless --path . --script res://standalone/line_guide_check.gd
# The line_guide setting draws one guide at that column; 0 or the
# line_guide_visible toggle off draws none, and the column is kept.
# Doesn't save: values are set on the config in memory only.

var failures : int = 0


func _initialize() -> void:
	var settings : GeneralSettings = GeneralSettings.new()
	var code_edit : CodeEdit = CodeEdit.new()
	root.add_child(code_edit)

	settings.apply(code_edit)
	_expect(Array(code_edit.line_length_guidelines) == [80], "default guides %s" % [code_edit.line_length_guidelines])
	settings._config.set_value(GeneralSettings.SECTION, "line_guide_visible", false)
	settings.apply(code_edit)
	_expect(code_edit.line_length_guidelines.is_empty(), "hidden still draws %s" % [code_edit.line_length_guidelines])
	settings._config.set_value(GeneralSettings.SECTION, "line_guide_visible", true)
	settings.apply(code_edit)
	_expect(Array(code_edit.line_length_guidelines) == [80], "shown again %s" % [code_edit.line_length_guidelines])
	settings._config.set_value(GeneralSettings.SECTION, "line_guide", 0)
	settings.apply(code_edit)
	_expect(code_edit.line_length_guidelines.is_empty(), "0 still draws %s" % [code_edit.line_length_guidelines])

	var panel : GeneralPanel = GeneralPanel.new()
	root.add_child(panel)
	await process_frame
	panel.settings = settings
	_expect(panel._line_guide.value == 0, "panel shows %s" % panel._line_guide.value)
	_expect(panel._toggles["line_guide_visible"].button_pressed, "toggle shows on")
	var glyph : String = "\U0F046D"
	_expect(ThemeDB.get_project_theme().default_font.has_char(glyph.unicode_at(0)), "font has the guide glyph")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
