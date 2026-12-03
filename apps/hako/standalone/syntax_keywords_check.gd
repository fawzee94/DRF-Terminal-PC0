extends SceneTree

# godot --headless --path . --script res://standalone/syntax_keywords_check.gd
# Reads syntax.cfg, never saves it (no edits go through the panel's fields).
# A language's fold button slides its body (built on first open) instead
# of rebuilding the panel.

var failures : int = 0


func _initialize() -> void:
	_expect(SyntaxSettings.unmatchable_keywords(["@export", "var", "my_kw", "a-b", "2d"]) == ["@export", "a-b", "2d"], "unmatchable keywords found")
	_expect(SyntaxSettings.unmatchable_keywords([]) == [], "empty list")

	var panel : SyntaxPanel = SyntaxPanel.new()
	root.add_child(panel)
	var settings : SyntaxSettings = SyntaxSettings.new()
	settings.load()
	panel.settings = settings
	panel._open[0] = true
	panel._rebuild()
	await process_frame
	panel._blocks[0].groups[0].keywords = ["@export", "var"]
	panel._show_clashes()
	var note : Label = panel._keyword_notes[0][0]
	_expect(note.visible and "\"@export\" never matches" in note.text, "note shown: %s" % note.text)
	_expect(not "\"var\"" in note.text, "valid keyword not listed")
	_expect(panel._keyword_boxes[0][0].theme_type_variation == &"WarningTextEdit", "box gets the warning look")

	panel._blocks[0].groups[0].keywords = ["var"]
	panel._show_clashes()
	_expect(not note.visible, "note hidden once fixed")

	await _check_fold(panel)

	print("FAILURES: %d" % failures)
	quit()


func _check_fold(panel : SyntaxPanel) -> void:
	panel._open.fill(false)
	panel._rebuild()
	await process_frame
	var index : int = 1 if panel._blocks.size() > 1 else 0
	var language : Node = panel._reveals[index].get_parent()
	var reveal : Reveal = panel._reveals[index]
	_expect(reveal.get_child_count() == 0 and not reveal.visible, "folded: no body built")

	panel._on_fold_toggled(index)
	_expect(reveal.get_child_count() == 1 and reveal.is_sliding() and reveal.is_open, "opening builds the body and slides")
	_expect(panel._fold_buttons[index].text == SyntaxPanel.OPEN_GLYPH, "button shows open")
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(reveal.visible and reveal.get_combined_minimum_size().y > 0.0, "open: body shown")
	_expect(is_instance_valid(language) and language.is_inside_tree() and panel._reveals[index] == reveal, "no rebuild: same language node")
	_expect(panel._keyword_boxes[index].size() == panel._blocks[index].groups.size(), "keyword boxes known for the warnings")

	var body : Node = reveal.get_child(0)
	panel._on_fold_toggled(index)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(not reveal.visible and reveal.get_child(0) == body and panel._fold_buttons[index].text == SyntaxPanel.FOLDED_GLYPH, "closing slides shut, body kept")


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
