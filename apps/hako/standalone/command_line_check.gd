extends SceneTree

# godot --headless --path . --script res://standalone/command_line_check.gd
# Command-line arguments become absolute paths: relative ones against the
# shell's folder, flags and Godot's own paths skipped. Then the editor
# opens them after the session: the last one active. A path not made yet
# opens empty; its first save makes it and its folders, with a message.
# A folder opens as a folder project (the existing one if there is).
# Builds the whole editor: run it with the user files backed up.

var failures : int = 0


func _initialize() -> void:
	var args : PackedStringArray = ["notes.md", "../x/a.gd", "/etc/hosts", "--verbose", "-v", "res://main.tscn", "./b.txt", ""]
	var paths : Array[String] = CommandLine.absolute_paths(args, "/home/me/docs")
	_expect(paths == ["/home/me/docs/notes.md", "/home/me/x/a.gd", "/etc/hosts", "/home/me/docs/b.txt"], "absolute paths: %s" % [paths])

	var dir : String = ProjectSettings.globalize_path("user://command_line_check")
	DirAccess.make_dir_recursive_absolute(dir)
	var first : String = dir.path_join("first.md")
	var second : String = dir.path_join("second.gd")
	FileAccess.open(first, FileAccess.WRITE).store_string("# One\n")
	FileAccess.open(second, FileAccess.WRITE).store_string("func go():\n\tpass\n")
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.open_paths([first, second])
	await process_frame
	var manager : DocumentManager = editor.document_manager
	_expect(first in manager.code_edits and second in manager.code_edits, "both opened")
	_expect(manager.active_path == second, "the last one active: %s" % manager.active_path)

	# a path not made yet, in folders not made yet: empty, made on save
	var base : String = dir.path_join("new")
	_expect(FileOps.missing_folders(base.path_join("deeper")) == [base, base.path_join("deeper")], "missing folders, outermost first")
	var fresh : String = base.path_join("deeper/notes.md")
	editor.open_paths([fresh])
	await process_frame
	_expect(fresh in manager.code_edits and manager.active_path == fresh and manager.code_edits[fresh].text == "", "missing file: opened empty, active")
	_expect(not manager.is_dirty(fresh), "missing file: not unsaved until typed in")
	manager.code_edits[fresh].text = "hello"
	manager.save_current()
	await process_frame
	_expect(FileAccess.get_file_as_string(fresh) == "hello", "first save makes the file and its folders")
	var notices : Array = editor.find_children("*", "AcceptDialog", false, false).filter(func(dialog : AcceptDialog) -> bool: return "Created folders for notes.md" in dialog.dialog_text)
	_expect(notices.size() == 1 and base.path_join("deeper") in notices[0].dialog_text, "a message names the folders made")
	for made : String in [fresh, base.path_join("deeper"), base]:
		DirAccess.remove_absolute(made)
	# a folder: its folder project, made once, switched to after that
	var count : int = manager.projects.projects.size()
	editor.open_paths([dir])
	var index : int = manager.projects.current
	_expect(manager.projects.projects.size() == count + 1 and manager.projects.projects[index].get("root") == dir, "folder: a new folder project")
	manager.switch_project(0)
	editor.open_paths([dir + "/"])
	_expect(manager.projects.projects.size() == count + 1 and manager.projects.current == index, "same folder again: switched to it, no copy")
	editor.free()
	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + message)
