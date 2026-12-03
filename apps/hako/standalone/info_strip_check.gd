extends SceneTree

# godot --headless --path . --script res://standalone/info_strip_check.gd
# Writes its own user://session.json and builds the whole editor (writes
# layout.cfg / general.cfg): back up the user files first.
# Collapsed, the info strip sits beside the toolbar in the band the editor
# left free (bottom or top, left or right of the bar): the file name, Ln /
# Col, Sel while selecting, live (the details start hidden, a click on the
# name shows / hides them, saved); the name whole and centred on the row;
# the groups spread over the row, re-spaced when Sel shows and on resize;
# a new document fades it through; unsaved colours the name. Expanded,
# it's hidden.

const SESSION_PATH : String = "user://session.json"
const SLIDE_WAIT : float = StandaloneEditor.SIDEBAR_SLIDE_SECONDS + InfoStrip.FADE_SECONDS + 0.1

var failures : int = 0


func _initialize() -> void:
	var dir : String = ProjectSettings.globalize_path("res://docs")
	var paths : Array[String] = [dir.path_join("features.md"), dir.path_join("tasks.md")]
	var session : Dictionary = {"projects": [{"name": "check", "paths": paths, "active": paths[1]}], "current": 0, "views": {}}
	FileAccess.open(SESSION_PATH, FileAccess.WRITE).store_string(JSON.stringify(session))

	await process_frame
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1200, 800)
	await create_timer(StandaloneEditor.APP_FADE_SECONDS + 0.2).timeout
	var sidebar : Sidebar = editor.sidebar
	var strip : InfoStrip = editor.info_strip
	var bar : Control = editor.sidebar_margin
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = false
	sidebar.general_panel._toggles["toolbar_top"].button_pressed = false
	if sidebar.collapsed:
		sidebar.collapse_button.pressed.emit()
		await create_timer(SLIDE_WAIT).timeout
	_expect(not strip.visible, "expanded: no strip")

	sidebar.collapse_button.pressed.emit()
	await create_timer(SLIDE_WAIT).timeout
	_expect(strip.visible and strip.modulate.a == 1.0, "collapsed: the strip fades in")

	# details: closed (the default), the name opens them with a fade
	strip.set_details_open(false)
	await create_timer(InfoStrip.FADE_SECONDS + 0.05).timeout
	_expect(not strip._lines.is_visible_in_tree() and not strip._column.is_visible_in_tree(), "details closed: just the name")
	_expect(_saved_open() == false, "closed saved")
	var click : InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	strip._file_label._gui_input(click)
	await process_frame
	_expect(strip.details_open() and strip._lines.is_visible_in_tree() and strip._details.modulate.a < 1.0, "a click on the name fades the details in")
	_expect(_saved_open() == true, "open saved")
	await create_timer(InfoStrip.FADE_SECONDS + 0.05).timeout
	_expect(strip.position.x >= bar.position.x + bar.size.x and strip.position.x < bar.position.x + bar.size.x + 20.0, "right next to the bar: %.0f, bar ends %.0f" % [strip.position.x, bar.position.x + bar.size.x])
	_expect(strip.position.y >= bar.position.y and strip.position.y + strip.size.y <= bar.position.y + bar.size.y + 1.0, "on the bar's row")
	# it stops 8px before the minimap; follows the minimap's switch and width
	var panel : GeneralPanel = sidebar.general_panel
	panel._toggles["draw_minimap"].button_pressed = true
	panel._minimap_width.value = 50
	await process_frame
	await process_frame
	var code_end : float = editor.document_manager.code_edits[paths[1]].get_global_rect().end.x
	var strip_end : float = strip.get_global_rect().end.x
	_expect(strip_end <= code_end - 50.0 - StandaloneEditor.SIDE_GAP and strip_end > code_end - 50.0 - StandaloneEditor.SIDE_GAP - 30.0, "ends before the minimap: %.0f, code ends %.0f" % [strip_end, code_end])
	panel._minimap_width.value = 150
	await process_frame
	await process_frame
	_expect(absf((strip_end - strip.get_global_rect().end.x) - 100.0) <= 1.0, "a 100px wider minimap: 100px shorter strip (%.0f)" % (strip_end - strip.get_global_rect().end.x))
	panel._toggles["draw_minimap"].button_pressed = false
	await process_frame
	await process_frame
	_expect(strip.get_global_rect().end.x > strip_end, "no minimap: up to the code's edge (%.0f)" % strip.get_global_rect().end.x)
	panel._minimap_width.value = 50
	panel._toggles["draw_minimap"].button_pressed = true
	await process_frame
	await process_frame
	# it fits the toolbar's row: nothing taller than the bar's content
	_expect(strip.get_combined_minimum_size().y <= strip.size.y + 0.5, "fits the row: needs %.0f px of %.0f" % [strip.get_combined_minimum_size().y, strip.size.y])
	_expect(strip._file_label.name_label.get_theme_font_size("font_size") == 16, "the name at 16: %d" % strip._file_label.name_label.get_theme_font_size("font_size"))
	_expect(strip._lines.theme_type_variation == &"TinyLabel" and strip._lines.get_theme_font_size("font_size") < strip._file_label.name_label.get_theme_font_size("font_size"), "Ln / Col / Sel tiny: %d" % strip._lines.get_theme_font_size("font_size"))
	_expect(strip._file_label.ext_label.theme_type_variation == &"ExtLabel", "the extension as in the header")
	# the extension and dot are padded to the name's middle: a smaller name, other padding
	var strip_pad : float = strip._file_label.ext_label.get_theme_stylebox("normal").content_margin_top
	var header_pad : float = sidebar.current_file_label.ext_label.get_theme_stylebox("normal").content_margin_top
	_expect(not is_equal_approx(strip_pad, header_pad), "the extension re-lines up with the smaller name: %.1f vs header %.1f" % [strip_pad, header_pad])
	var code_bottom : float = editor.editor_margin.get_global_rect().end.y - editor.editor_margin.get_theme_constant("margin_bottom")
	_expect(strip.get_global_rect().position.y >= code_bottom - 1.0, "below the code, not over it")
	_expect(strip._file_label.name_label.text == "tasks" and strip._file_label.ext_label.text == "MD", "the file name, styled: %s" % strip._file_label.name_label.text)
	var name_label : Label = strip._file_label.name_label
	_expect(name_label.size.x >= name_label.get_minimum_size().x and name_label.size.x > 20.0 and name_label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "the whole name shows: %.0f px" % name_label.size.x)
	var file_rect : Rect2 = strip._file_label.get_global_rect()
	var strip_rect : Rect2 = strip.get_global_rect()
	_expect(absf(file_rect.get_center().y - strip_rect.get_center().y) <= 1.0, "the name is centred on the row: %.1f vs %.1f" % [file_rect.get_center().y, strip_rect.get_center().y])
	var col_group : Control = strip._column.get_parent()
	var last_group : Control = strip._words.get_parent()
	_expect(absf(last_group.get_global_rect().end.x - strip_rect.end.x) <= 1.0, "the groups reach the row's end: %.0f vs %.0f" % [last_group.get_global_rect().end.x, strip_rect.end.x])
	var lines_rect : Rect2 = strip._lines.get_parent().get_global_rect()
	var gaps : Array[float] = [lines_rect.position.x - file_rect.end.x, col_group.get_global_rect().position.x - lines_rect.end.x]
	_expect(gaps[0] > 50.0 and absf(gaps[0] - gaps[1]) <= 2.0, "spread with equal gaps: %s" % [gaps])

	var code_edit : CodeEdit = editor.document_manager.code_edits[paths[1]]
	code_edit.set_caret_line(5)
	code_edit.set_caret_column(3)
	# caret_changed comes at the end of the frame
	await process_frame
	_expect(strip._lines.text.begins_with("Ln 6 /") and strip._column.text == "Col 4", "Ln / Col follow the caret: %s %s" % [strip._lines.text, strip._column.text])
	_expect(not strip._selection.is_visible_in_tree(), "no selection, no Sel")
	var words_expected : String = FileInfoPanel.words_text(FileInfoPanel.word_count(code_edit.text))
	_expect(strip._words.is_visible_in_tree() and strip._words.text == words_expected and strip._words.theme_type_variation == &"TinyLabel", "the word count, tiny: %s" % strip._words.text)
	_expect(strip._words.get_parent().get_index() > strip._column.get_parent().get_index() and strip._words.get_parent().get_index() < strip._selection.get_parent().get_index(), "words between Col and Sel")
	code_edit.select(5, 0, 5, 3)
	code_edit.caret_changed.emit()
	_expect(strip._selection.is_visible_in_tree() and strip._selection.text == "Sel 3 · 1 word", "Sel while selecting, with its words: %s" % strip._selection.text)
	await process_frame
	var row_end : float = strip.get_global_rect().end.x
	_expect(absf(strip._selection.get_parent().get_global_rect().end.x - row_end) <= 1.0 and strip._column.get_parent().get_global_rect().end.x < row_end - 20.0, "Sel takes the end, the others move over")
	var before_resize : float = strip._column.get_parent().get_global_rect().position.x
	editor.size = Vector2(1000, 800)
	await process_frame
	await process_frame
	_expect(strip._column.get_parent().get_global_rect().position.x < before_resize - 50.0 and absf(strip._selection.get_parent().get_global_rect().end.x - strip.get_global_rect().end.x) <= 1.0, "a narrower window re-spaces them: %.0f from %.0f" % [strip._column.get_parent().get_global_rect().position.x, before_resize])
	editor.size = Vector2(1200, 800)
	await process_frame
	code_edit.deselect()

	editor.document_manager.switch_to(paths[0])
	_expect(editor._strip_swap.is_playing() and strip._file_label.name_label.text == "tasks", "a new document fades through, old name first")
	await create_timer(ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1).timeout
	_expect(strip._file_label.name_label.text == "features", "then the new name")
	var features_edit : CodeEdit = editor.document_manager.code_edits[paths[0]]
	var words_before : int = FileInfoPanel.word_count(features_edit.text)
	features_edit.insert_text_at_caret(" zz ")
	await process_frame
	await create_timer(FileInfoPanel.WORDS_DELAY_SECONDS + 0.05).timeout
	_expect(strip._words.text == FileInfoPanel.words_text(words_before + 1), "the word count follows typing: %s" % strip._words.text)
	_expect(strip._file_label.name_label.has_theme_color_override("font_color"), "unsaved: the name takes the unsaved colour")
	features_edit.undo()
	await process_frame
	_expect(not strip._file_label.name_label.has_theme_color_override("font_color"), "saved state again: plain name")

	# toolbar on top: the strip moves with the bar
	sidebar.general_panel._toggles["toolbar_top"].button_pressed = true
	await process_frame
	await process_frame
	_expect(strip.position.y >= bar.position.y and strip.position.y + strip.size.y <= bar.position.y + bar.size.y + 1.0 and bar.position.y < 1.0 + editor.layout.position.y, "toolbar on top: the strip on its row too")
	# sidebar on the right: the strip ends next to the bar
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = true
	await process_frame
	await process_frame
	_expect(strip.position.x + strip.size.x <= bar.position.x and strip.position.x + strip.size.x > bar.position.x - 20.0, "sidebar on the right: ends next to the bar")
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = false
	sidebar.general_panel._toggles["toolbar_top"].button_pressed = false

	# a second click fades them out
	strip._file_label._gui_input(click)
	await process_frame
	_expect(not strip.details_open() and strip._details.visible and strip._details.modulate.a < 1.0, "a second click fades them out")
	await create_timer(InfoStrip.FADE_SECONDS + 0.05).timeout
	_expect(not strip._details.visible, "then hidden")

	sidebar.collapse_button.pressed.emit()
	await create_timer(InfoStrip.FADE_SECONDS / 2.0).timeout
	_expect(strip.visible and strip.modulate.a < 1.0, "expanding: the strip fades out")
	await create_timer(SLIDE_WAIT).timeout
	_expect(not strip.visible, "expanded: hidden")

	print("FAILURES: %d" % failures)
	quit()


func _saved_open() -> Variant:
	var config : ConfigFile = ConfigFile.new()
	config.load(InfoStrip.SETTINGS_PATH)
	return config.get_value("info_strip", "open", null)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
