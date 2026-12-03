extends SceneTree

# godot --headless --path . --script res://standalone/current_file_label_check.gd
# The file header: the capital extension and the name without it; a file
# with no extension shows the file glyph, dimmed, and its whole name.
# Writes no user files.

var failures : int = 0


func _initialize() -> void:
	var label : CurrentFileLabel = load("res://standalone/current_file_label.tscn").instantiate()
	root.add_child(label)
	await process_frame
	label.show_path("/home/notes.md")
	_expect(label.ext_label.text == "MD" and label.ext_label.modulate.a == 1.0 and label.name_label.text == "notes", "notes.md: MD, notes")
	label.show_path("/home/Documents/test2")
	_expect(label.ext_label.text == TreeRow.FILE_GLYPH and label.ext_label.modulate.a == 0.5 and label.name_label.text == "test2", "test2: dim file glyph, whole name")
	label.show_path("Untitled-3")
	_expect(label.ext_label.text == TreeRow.FILE_GLYPH and label.name_label.text == "Untitled-3", "Untitled-3: file glyph")
	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + message)
