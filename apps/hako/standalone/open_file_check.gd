extends SceneTree

# godot --headless --path . --script res://standalone/open_file_check.gd
# An opened file shows its text, isn't dirty, has no undo history and
# detects tabs / spaces. Writes user://session.json and two temp files:
# back up the user folder first.

const TABS : String = "func a():\n\tpass\n"
const SPACES : String = "func a():\n    pass\n    pass\n"

var failures : int = 0


func _initialize() -> void:
	var area : MarginContainer = MarginContainer.new()
	root.add_child(area)
	var manager : DocumentManager = DocumentManager.new(area)
	for text : String in [TABS, SPACES]:
		var path : String = ProjectSettings.globalize_path("user://open_file_check_%d.gd" % text.length())
		var file : FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		manager.open_file(path)
		await process_frame
		var code_edit : CodeEdit = manager.code_edits[path]
		var label : String = "spaces" if text == SPACES else "tabs"
		_expect(code_edit.text == text, "%s: text matches the file" % label)
		_expect(not manager.is_dirty(path), "%s: not dirty" % label)
		_expect(not code_edit.has_undo(), "%s: no undo history" % label)
		_expect(code_edit.indent_use_spaces == (text == SPACES), "%s: indentation detected" % label)
		DirAccess.remove_absolute(path)

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)
