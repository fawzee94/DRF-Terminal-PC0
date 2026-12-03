extends SceneTree

# godot --headless --path . --script res://standalone/file_info_check.gd
# The column text sits unstretched beside the selection, at its full width.
# toggle() flips and saves the open state (writes layout.cfg: back it up).
# Words: anything between whitespace, grouped by thousands, counted once
# typing pauses; a selection adds its own count to Sel; the count sits
# beside the size.

var failures : int = 0


func _initialize() -> void:
	var panel : FileInfoPanel = FileInfoPanel.new()
	root.add_child(panel)
	panel._column.text = "Col 12"
	await process_frame
	var full : float = panel._column.get_theme_font("font").get_string_size("Col 12", HORIZONTAL_ALIGNMENT_LEFT, -1, panel._column.get_theme_font_size("font_size")).x
	_expect(panel._column.size.x >= full - 1.0, "column %.0f wide, text needs %.0f" % [panel._column.size.x, full])

	_check_toggle(panel)
	await _check_words(panel)

	print("FAILURES: %d" % failures)
	quit()


# toggle flips open, tells whoever reveals it, and saves it
func _check_toggle(panel : FileInfoPanel) -> void:
	var told : Array = []
	panel.open_changed.connect(func(open : bool) -> void: told.append(open))
	var was_open : bool = panel.open
	panel.toggle()
	_expect(panel.open != was_open and told == [panel.open], "toggle tells %s" % [told])
	var config : ConfigFile = ConfigFile.new()
	config.load(FileInfoPanel.SETTINGS_PATH)
	_expect(config.get_value("file_info", "open") == panel.open, "toggle saves")


func _check_words(panel : FileInfoPanel) -> void:
	_expect(FileInfoPanel.word_count("") == 0 and FileInfoPanel.word_count("  \n\t ") == 0, "no words in blank text")
	_expect(FileInfoPanel.word_count("foo_bar(x) # done\n\tnext\r\nline") == 5, "whitespace splits words: %d" % FileInfoPanel.word_count("foo_bar(x) # done\n\tnext\r\nline"))
	_expect(FileInfoPanel.words_text(1) == "1 word" and FileInfoPanel.words_text(0) == "0 words" and FileInfoPanel.words_text(999) == "999 words", "singular / plural")
	_expect(FileInfoPanel.words_text(1204) == "1,204 words" and FileInfoPanel.words_text(1234567) == "1,234,567 words", "thousands grouped")

	var code_edit : CodeEdit = CodeEdit.new()
	root.add_child(code_edit)
	code_edit.text = "one two three"
	panel.track(code_edit)
	_expect(panel._words.text == "3 words", "counted when tracked: %s" % panel._words.text)
	_expect(panel._words.get_parent() == panel._size.get_parent() and panel._words.theme_type_variation == &"TinyLabel", "beside the size, tiny")
	code_edit.set_caret_column(code_edit.get_line(0).length())
	code_edit.insert_text_at_caret(" four")
	# Godot sends text_changed at the frame's end; sent now, so the check
	# doesn't hang on how long a headless frame takes
	code_edit.text_changed.emit()
	_expect(panel._words.text == "3 words" and not panel._words_timer.is_stopped(), "not counted while typing, the pause running: %s" % panel._words.text)
	await create_timer(FileInfoPanel.WORDS_DELAY_SECONDS + 0.05).timeout
	_expect(panel._words.text == "4 words", "counted once typing pauses: %s" % panel._words.text)
	code_edit.select(0, 0, 0, 7)
	code_edit.caret_changed.emit()
	_expect(panel._selection.text == "Sel 7 · 2 words", "a selection counts its words: %s" % panel._selection.text)
	code_edit.deselect()
	code_edit.caret_changed.emit()
	_expect(panel._selection.text == "Sel 0", "no selection, plain Sel: %s" % panel._selection.text)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
