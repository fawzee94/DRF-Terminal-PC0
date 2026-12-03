extends SceneTree

# godot --headless --path . --script res://standalone/restore_batch_check.gd
# Restoring a session (saves and sidebar refreshes batched) still lists
# every file, selects the saved active one and leaves the session saved.
# Overwrites user://session.json: back up the user folder first.

const SESSION_PATH : String = "user://session.json"

var failures : int = 0


func _initialize() -> void:
	var dir : String = ProjectSettings.globalize_path("res://docs")
	var paths : Array[String] = []
	for file : String in ["features.md", "tasks.md", "open_items.md", "code_rules.md"]:
		paths.append(dir.path_join(file))
	var active : String = paths[2]
	var projects : Array = [{"name": "check", "paths": paths, "active": active}]
	var file : FileAccess = FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"projects": projects, "current": 0, "views": {}}))
	file.close()

	await process_frame
	var scene : Node = load("res://standalone/editor.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var sidebar : Node = scene.find_children("Sidebar", "", true, false)[0]
	_expect(sidebar.paths == paths, "sidebar lists the files: %s" % [sidebar.paths.map(func(p : String) -> String: return p.get_file())])
	_expect(sidebar.open_files_tree._tree.selected() == [active], "active file selected in the tree")
	_expect(sidebar.active_path == active, "sidebar shows the active file")

	var saved : Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SESSION_PATH))
	var saved_paths : Array = saved.projects[0].paths
	_expect(saved_paths == paths and saved.projects[0].active == active, "session saved with the same files")
	_expect(saved.views.size() == paths.size(), "session saved a view per file: %d" % saved.views.size())

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)
