extends SceneTree

# godot --headless --path . --script res://standalone/move_document_check.gd
# After a file or folder moves on disk, its open documents follow: text,
# undo and unsaved state kept, syntax for the new extension, the shown
# tab stays shown (no switch). Writes user://session.json and temp files:
# back up the user folder first.

var failures : int = 0


func _initialize() -> void:
	var area : MarginContainer = MarginContainer.new()
	root.add_child(area)
	var manager : DocumentManager = DocumentManager.new(area)
	var dir : String = ProjectSettings.globalize_path("user://move_document_check")
	_remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir.path_join("src"))
	var a : String = dir.path_join("a.txt")
	var b : String = dir.path_join("b.txt")
	var x : String = dir.path_join("src/x.gd")
	var y : String = dir.path_join("src/y.gd")
	for path : String in [a, b, x, y]:
		_write(path, "text")
		manager.open_file(path)
	await process_frame
	var switched : Array[String] = []
	var dirty_events : Array = []
	manager.document_switched.connect(func(path : String) -> void: switched.append(path))
	manager.dirty_changed.connect(func(path : String, dirty : bool) -> void: dirty_events.append([path, dirty]))

	# a background file with unsaved edits, renamed .txt -> .gd
	manager.switch_to(b)
	var b_edit : CodeEdit = manager.code_edits[b]
	# typed (setting .text from code isn't an edit: no text_changed)
	b_edit.text = ""
	b_edit.insert_text_at_caret("# b edits")
	await process_frame
	manager.switch_to(a)
	switched.clear()
	var b2 : String = dir.path_join("b.gd")
	_expect(not b_edit.has_comment_delimiter("#"), "before: .txt has no # comments")
	FileOps.move(b, b2)
	manager.move_path(b, b2)
	_expect(manager.code_edits.get(b2) == b_edit and not b in manager.code_edits, "renamed: same editor under the new path")
	_expect(b_edit.text == "# b edits" and b_edit.has_undo(), "renamed: text and undo kept")
	_expect(manager.is_dirty(b2) and [b2, true] in dirty_events, "renamed: still unsaved, reported: %s" % [dirty_events])
	_expect(b_edit.has_comment_delimiter("#"), "renamed: .gd syntax")
	_expect(manager.active_path == a and manager.code_edits[a].visible and not b_edit.visible and switched.is_empty(), "renamed in the background: no switch")
	_expect(b2 in manager.projects.paths() and not b in manager.projects.paths(), "renamed: project paths follow")

	# the shown file renamed: still shown, under the new name
	var a2 : String = dir.path_join("a2.txt")
	FileOps.move(a, a2)
	manager.move_path(a, a2)
	_expect(manager.active_path == a2 and manager.code_edits[a2].visible and manager.projects.active() == a2, "shown file renamed: still shown")

	# a folder with two open files
	var lib : String = dir.path_join("lib")
	FileOps.move(dir.path_join("src"), lib)
	manager.move_path(dir.path_join("src"), lib)
	_expect(lib.path_join("x.gd") in manager.code_edits and lib.path_join("y.gd") in manager.code_edits and not x in manager.code_edits and not y in manager.code_edits, "folder moved: both open files follow")
	_expect(manager.active_path == a2, "folder moved: the shown file stays")
	var session : Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DocumentManager.SESSION_PATH))
	_expect(session.views.has(lib.path_join("x.gd")) and not session.views.has(x), "session saved with the new paths")

	for path : String in manager.code_edits.keys():
		manager.close_document(path)
	_remove_tree(dir)
	print("FAILURES: %d" % failures)
	quit()


func _write(path : String, text : String) -> void:
	var file : FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_tree(path : String) -> void:
	var access : DirAccess = DirAccess.open(path)
	if access == null:
		return
	access.include_hidden = true
	for name : String in access.get_directories():
		_remove_tree(path.path_join(name))
	for name : String in access.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
