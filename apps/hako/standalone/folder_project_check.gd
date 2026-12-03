extends SceneTree

# godot --headless --path . --script res://standalone/folder_project_check.gd
# Folder projects in DocumentManager: a file inside a root joins its
# folder project, outside files share one linked ordinary project (made
# again when closed), an Untitled saved outside moves there, and a
# restored session keeps files where they were. Backs up and restores
# user://session.json; temp folders are deleted at the end.

const SESSION : String = "user://session.json"
const BACKUP : String = "user://session.json.folder_project_check"

var failures : int = 0
var area : MarginContainer
var manager : DocumentManager


func _initialize() -> void:
	DirAccess.copy_absolute(SESSION, BACKUP)
	var base : String = OS.get_cache_dir().path_join("folder_project_check_%d" % Time.get_ticks_usec())
	var game_dir : String = base.path_join("game")
	var away : String = base.path_join("away")
	for path : String in [game_dir.path_join("a.gd"), game_dir.path_join("sub/b.gd"), away.path_join("e.txt"), away.path_join("f.txt"), away.path_join("g.txt")]:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		FileAccess.open(path, FileAccess.WRITE).store_string("x\n")

	area = MarginContainer.new()
	root.add_child(area)
	manager = DocumentManager.new(area)
	await process_frame

	manager.new_folder_project(game_dir)
	var game : int = manager.projects.current
	_expect(ProjectList.is_folder(manager.projects.projects[game]) and manager.projects.projects[game].name == "game", "new folder project is current")

	manager.switch_project(0)
	manager.open_file(game_dir.path_join("a.gd"))
	_expect(manager.projects.current == game and game_dir.path_join("a.gd") in manager.projects.projects[game].paths, "file inside the root joins the folder project from another project")

	manager.open_file(away.path_join("e.txt"))
	var outside : int = manager.projects.current
	_expect(outside != game and manager.projects.projects[outside].get("outside_of", "") == game_dir, "outside file: a linked ordinary project")
	manager.switch_project(game)
	manager.open_file(away.path_join("f.txt"))
	_expect(manager.projects.current == outside and manager.projects.projects[outside].paths.size() == 2, "second outside file: same project")

	for path : String in manager.projects.projects[outside].paths.duplicate():
		manager.close_document(path)
	manager.remove_project(outside)
	manager.switch_project(_index_of_root(game_dir))
	manager.open_file(away.path_join("g.txt"))
	_expect(manager.projects.projects[manager.projects.current].get("outside_of", "") == game_dir, "outside project closed: a new linked one")
	outside = manager.projects.current

	manager.switch_project(_index_of_root(game_dir))
	manager.new_document()
	manager.save_as(away.path_join("saved.txt"))
	_expect(manager.projects.owner_of(away.path_join("saved.txt")) == outside, "Untitled saved outside the root moves to the outside project")

	manager.set_project_option(_index_of_root(game_dir), "hidden_extensions", [".uid"])
	manager.save_session()
	var saved : Dictionary = {}
	for index : int in manager.projects.projects.size():
		saved[index] = manager.projects.projects[index].paths.duplicate()
	area.queue_free()
	await process_frame
	area = MarginContainer.new()
	root.add_child(area)
	manager = DocumentManager.new(area)
	manager.restore_session()
	await process_frame
	var same : bool = true
	for index : int in saved:
		for path : String in saved[index]:
			same = same and manager.projects.owner_of(path) == index
	_expect(same, "restored session: every file in its saved project")
	var restored : Dictionary = manager.projects.projects[_index_of_root(game_dir)]
	_expect(restored.hidden_extensions == [".uid"] and restored.name == "game", "restored folder fields")

	area.queue_free()
	_remove_tree(base)
	DirAccess.copy_absolute(BACKUP, SESSION)
	DirAccess.remove_absolute(BACKUP)
	print("FAILURES: %d" % failures)
	quit()


func _index_of_root(folder : String) -> int:
	for index : int in manager.projects.projects.size():
		if manager.projects.projects[index].get("root", "") == folder:
			return index
	return -1


func _remove_tree(dir : String) -> void:
	for name : String in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(name))
	for name : String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)
