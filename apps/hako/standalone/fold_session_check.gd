extends SceneTree

# godot --headless --path . --script res://standalone/fold_session_check.gd
# Writes user://session.json: back it up first.
# Folds are saved with the file's disk time, left out while the file has
# unsaved edits, and dropped when the file changed outside the app.

const FILE_PATH : String = "user://fold_session_check.txt"

var failures : int = 0


func _initialize() -> void:
	var area : Control = Control.new()
	root.add_child(area)
	var file : FileAccess = FileAccess.open(FILE_PATH, FileAccess.WRITE)
	file.store_string("a:\n\tb\nc:\n\td\n")
	file.close()
	var path : String = ProjectSettings.globalize_path(FILE_PATH)
	var manager : DocumentManager = DocumentManager.new(area)
	manager.open_file(path)
	await process_frame
	var code_edit : CodeEdit = manager.code_edits[path]
	code_edit.fold_line(2)

	var view : Dictionary = _saved_view(manager, path)
	_expect(view.get("folds") == [2.0], "saved folds %s" % [view.get("folds")])
	_expect(int(view.get("mtime", 0)) == FileAccess.get_modified_time(path), "saved mtime %s" % [view.get("mtime")])

	code_edit.insert_line_at(0, "new")
	_expect(not _saved_view(manager, path).has("folds"), "dirty file saved folds")

	var stale : Dictionary = manager._without_stale_folds(path, {"folds": [2], "mtime": 1})
	_expect(not stale.has("folds"), "stale folds kept")
	var current : Dictionary = manager._without_stale_folds(path, view)
	_expect(current.has("folds"), "current folds dropped")

	DirAccess.remove_absolute(path)
	print("FAILURES: %d" % failures)
	quit()


func _saved_view(manager : DocumentManager, path : String) -> Dictionary:
	manager.save_session()
	var session : Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DocumentManager.SESSION_PATH))
	return session.views[path]


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
