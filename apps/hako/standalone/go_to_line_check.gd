extends SceneTree

# godot --headless --path . --script res://standalone/go_to_line_check.gd
# Go to line: "120" / "120:8" parse to a 0-based line and column, the line
# kept inside the document, anything else refused. The popup jumps the
# CodeEdit there, centres it, closes and gives the code focus; a wrong
# entry shows the warning style; closing without a jump refocuses too.

const NOT_A_LINE : Vector2i = GoToLinePopup.NOT_A_LINE

var failures : int = 0


func _initialize() -> void:
	_expect(GoToLinePopup.parse("12", 100) == Vector2i(11, 0), "a line")
	_expect(GoToLinePopup.parse(" 12:8 ", 100) == Vector2i(11, 7), "a line and column")
	_expect(GoToLinePopup.parse("500", 100) == Vector2i(99, 0) and GoToLinePopup.parse("0", 100) == Vector2i(0, 0) and GoToLinePopup.parse("-3", 100) == Vector2i(0, 0), "lines kept inside the document")
	_expect(GoToLinePopup.parse("12:0", 100) == Vector2i(11, 0), "column 0 is the start")
	for wrong : String in ["", "abc", "12:", "12:x", "1:2:3", "4.5"]:
		_expect(GoToLinePopup.parse(wrong, 100) == NOT_A_LINE, "refused: '%s'" % wrong)

	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(600, 300)
	var lines : PackedStringArray = []
	for i : int in 200:
		lines.append("line %d" % (i + 1))
	code_edit.text = "\n".join(lines)
	root.add_child(code_edit)
	var popup : GoToLinePopup = GoToLinePopup.new()
	root.add_child(popup)
	await process_frame

	popup.open(code_edit, Vector2i(10, 10))
	_expect(popup.visible and popup._field.has_focus(), "opens with the field focused")
	_expect(popup._field.placeholder_text.begins_with("Line 1 of 200"), "hint: '%s'" % popup._field.placeholder_text)
	popup._field.text = "abc"
	popup._field.text_changed.emit("abc")
	_expect(popup._field.theme_type_variation == &"WarningLineEdit", "not a number: warning style")
	popup._field.text_submitted.emit("abc")
	_expect(popup.visible and code_edit.get_caret_line() == 0, "not a number: no jump, stays open")
	popup._field.text = "150:4"
	popup._field.text_changed.emit("150:4")
	_expect(popup._field.theme_type_variation == &"", "a line: plain style")
	popup._field.text_submitted.emit("150:4")
	await process_frame
	_expect(code_edit.get_caret_line() == 149 and code_edit.get_caret_column() == 3, "jumped to 150:4: %d:%d" % [code_edit.get_caret_line() + 1, code_edit.get_caret_column() + 1])
	_expect(code_edit.get_first_visible_line() > 100, "scrolled there: first line %d" % code_edit.get_first_visible_line())
	_expect(not popup.visible and code_edit.has_focus(), "closed, the code has focus")

	popup.open(code_edit, Vector2i(10, 10))
	_expect(popup._field.text.is_empty() and popup._field.placeholder_text.begins_with("Line 150 of 200"), "reopens empty, hint follows the caret")
	popup.hide()
	await process_frame
	_expect(code_edit.has_focus() and code_edit.get_caret_line() == 149, "closed without a jump: focus back, caret kept")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
