extends SceneTree

# godot --headless --path . --script res://standalone/file_actions_check.gd
# The folder panel's menu actions, run by the editor on a temp folder:
# paste (copy / move, open tabs follow), duplicate, rename and set
# extension (dialogs, greyed with a reason on a clash), delete (always
# confirmed, names unsaved files, Cancel keeps all). The trash is swapped
# for a plain delete. Builds the whole editor and opens temp files:
# back up the user folder first.

var failures : int = 0
var editor : StandaloneEditor
var dir : String


func _initialize() -> void:
	_expect(FileOps.with_extension("a.md", "txt") == "a.txt" and FileOps.with_extension("a.md", "") == "a" and FileOps.with_extension("Makefile", "mk") == "Makefile.mk" and FileOps.with_extension(".bashrc", "sh") == ".bashrc.sh", "with_extension")
	editor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.trash = func(path : String) -> Error: return _remove_tree(path)
	var manager : DocumentManager = editor.document_manager
	dir = ProjectSettings.globalize_path("user://file_actions_check")
	_remove_tree(dir)
	for path : String in ["a.md", "b.md", "src/c.gd", "lib/keep.txt", "q.md", "q.txt"]:
		DirAccess.make_dir_recursive_absolute(_at(path).get_base_dir())
		_write(_at(path), "x")
	manager.new_folder_project(dir)
	manager.open_file(_at("a.md"))
	manager.open_file(_at("src/c.gd"))
	var c_edit : CodeEdit = manager.code_edits[_at("src/c.gd")]
	c_edit.insert_text_at_caret("edit ")
	await process_frame

	# paste after copy: twice, the second gets a copy name
	_act("copy", ["a.md"], "src")
	_act("copy", ["a.md"], "src")
	_expect(_exists("src/a.md") and _exists("src/a copy.md") and _exists("a.md"), "copy pasted twice: a.md, a copy.md")
	# paste after cut: moved
	_act("move", ["b.md"], "src")
	_expect(_exists("src/b.md") and not _exists("b.md"), "cut + paste: moved")
	# a folder with an unsaved open file moved: its tab follows
	_act("move", ["src/"], "lib")
	_expect(_exists("lib/src/c.gd") and manager.code_edits.get(_at("lib/src/c.gd")) == c_edit and manager.is_dirty(_at("lib/src/c.gd")), "folder moved: the open tab follows, still unsaved")
	_act("duplicate", ["a.md"], "")
	_expect(_exists("a copy.md"), "duplicate: a copy next to it")

	# rename: the dialog starts on the name; a taken name greys it
	_act("rename", ["a.md"], "")
	var rename : ConfirmationDialog = _dialog()
	var field : LineEdit = rename.find_children("*", "LineEdit", true, false)[0]
	_expect(field.text == "a.md" and field.get_selected_text() == "a", "rename: name in, stem selected")
	field.text = "q.md"
	field.text_changed.emit(field.text)
	_expect(rename.get_ok_button().disabled, "rename onto a taken name: greyed")
	field.text = "z.md"
	field.text_changed.emit(field.text)
	rename.confirmed.emit()
	rename.hide()
	_expect(_exists("z.md") and not _exists("a.md") and _at("z.md") in manager.code_edits, "renamed, the open tab follows")

	# set extension: shared extension in; a clash greys it
	_act("set_extension", ["q.md", "z.md", "lib/"], "")
	var extension : ConfirmationDialog = _dialog()
	var ext_field : LineEdit = extension.find_children("*", "LineEdit", true, false)[0]
	_expect(ext_field.text == "md", "set extension: the shared one in: %s" % ext_field.text)
	ext_field.text = ".txt"
	ext_field.text_changed.emit(ext_field.text)
	_expect(extension.get_ok_button().disabled, "q.txt exists: greyed")
	ext_field.text = ".rst"
	ext_field.text_changed.emit(ext_field.text)
	extension.confirmed.emit()
	extension.hide()
	_expect(_exists("q.rst") and _exists("z.rst") and _exists("lib/keep.txt") and _at("z.rst") in manager.code_edits, "extension set on the files only; open tab follows")

	# delete: asked, unsaved named; Cancel keeps; OK removes and closes tabs
	_act("delete", ["lib/", "q.rst"], "")
	var ask : ConfirmationDialog = _dialog()
	_expect(ask.dialog_text.contains("c.gd") and ask.dialog_text.contains("unsaved"), "delete asks, names the unsaved file: %s" % ask.dialog_text)
	ask.canceled.emit()
	ask.hide()
	_expect(_exists("lib/src/c.gd") and _exists("q.rst"), "Cancel: nothing deleted")
	_act("delete", ["lib/", "q.rst"], "")
	ask = _dialog()
	ask.confirmed.emit()
	ask.hide()
	_expect(not _exists("lib") and not _exists("q.rst") and not _at("lib/src/c.gd") in manager.code_edits, "deleted, its tab closed")

	# the Untitled drop's "Save in" dialog shares the name dialog
	manager.new_document()
	editor._ask_name_and_save(manager.active_path, dir)
	var save_in : ConfirmationDialog = _dialog()
	var name_field : LineEdit = save_in.find_children("*", "LineEdit", true, false)[0]
	_expect(save_in.get_ok_button().disabled and name_field.placeholder_text == "name.txt", "Save in: empty name greyed, placeholder")
	name_field.text = "u.txt"
	name_field.text_submitted.emit(name_field.text)
	_expect(_exists("u.txt") and _at("u.txt") in manager.code_edits, "Save in: Enter saves")

	for path : String in manager.code_edits.keys():
		manager.close_document(path)
	manager.remove_project(manager.projects.current)
	_remove_tree(dir)
	print("FAILURES: %d" % failures)
	quit()


func _act(action : String, relative : Array, target : String) -> void:
	var keys : Array[String] = []
	for path : String in relative:
		keys.append(_at(path.trim_suffix("/")) + ("/" if path.ends_with("/") else ""))
	editor._on_file_action_requested(action, keys, _at(target) if not target.is_empty() else "")


func _dialog() -> ConfirmationDialog:
	var open : Array = editor.get_children().filter(func(node : Node) -> bool: return node is ConfirmationDialog and node.visible)
	return open.back() if not open.is_empty() else ConfirmationDialog.new()


func _at(relative : String) -> String:
	return dir.path_join(relative)


func _exists(relative : String) -> bool:
	return FileAccess.file_exists(_at(relative)) or DirAccess.dir_exists_absolute(_at(relative))


func _write(path : String, text : String) -> void:
	var file : FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_tree(path : String) -> Error:
	if FileAccess.file_exists(path):
		return DirAccess.remove_absolute(path)
	var access : DirAccess = DirAccess.open(path)
	if access == null:
		return ERR_DOES_NOT_EXIST
	access.include_hidden = true
	for name : String in access.get_directories():
		_remove_tree(path.path_join(name))
	for name : String in access.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	return DirAccess.remove_absolute(path)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
