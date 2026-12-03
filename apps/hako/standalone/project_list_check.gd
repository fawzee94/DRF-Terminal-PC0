extends SceneTree

# godot --headless --path . --script res://standalone/project_list_check.gd
# Folder projects in ProjectList: defaults, which project a new file
# joins (project_for), the shared outside project, saved data round trip,
# the hidden-extensions parser. Pure: no files touched.

var failures : int = 0


func _initialize() -> void:
	_expect(ProjectList.parse_extensions("uid .Import, .uid") == [".uid", ".import"], "parse: dots, case, commas, duplicates")
	_expect(ProjectList.parse_extensions("  ") == [], "parse: empty")

	var list : ProjectList = ProjectList.new()
	list.add_path("/home/u/notes/a.txt")
	var game : int = list.add_folder("/tmp/x/game")
	var project : Dictionary = list.projects[game]
	_expect(project.name == "game" and ProjectList.is_folder(project) and not ProjectList.is_folder(list.projects[0]), "folder project named after its folder")
	_expect(project.show_hidden == false and project.hide_extensions == true and project.hidden_extensions == [] and project.open_folders == [], "defaults")
	var slash : int = list.add_folder("/")
	_expect(list.projects[slash].name == "/", "root folder named /")
	# it would hold every path below
	list.remove(slash)

	list.current = 0
	_expect(list.project_for("/home/u/notes/a.txt") == 0, "already open: stays where it is")
	_expect(list.project_for("/tmp/x/game/a.gd") == game, "inside a root from an ordinary project: the folder project")
	var outer : int = list.add_folder("/tmp/x")
	_expect(list.project_for("/tmp/x/game/sub/b.gd") == game and list.project_for("/tmp/x/c.gd") == outer, "nested roots: the deepest wins")
	_expect(list.project_for("/tmp/xy/c.gd") == 0, "a sibling folder with the same prefix isn't inside")
	_expect(list.project_for("/elsewhere/e.txt") == 0, "ordinary current, outside every root: current")

	list.current = game
	_expect(list.project_for("/elsewhere/e.txt") == -1, "folder project current, outside: needs its outside project")
	var outside : int = list.add_outside("/tmp/x/game")
	_expect(list.projects[outside].outside_of == "/tmp/x/game" and not ProjectList.is_folder(list.projects[outside]), "outside project linked, ordinary")
	list.current = game
	_expect(list.project_for("/elsewhere/e.txt") == outside, "then reused")

	var extensions : Array = [".uid"]
	list.set_option(game, "hidden_extensions", extensions)
	extensions.append(".import")
	_expect(list.projects[game].hidden_extensions == [".uid"], "set_option copies, handed-in array untouched")

	list.add_path("/elsewhere/e.txt")
	var restored : ProjectList = ProjectList.from_data(list.to_data())
	var again : Dictionary = restored.projects[game]
	_expect(again.root == "/tmp/x/game" and again.hidden_extensions == [".uid"] and again.paths == [], "round trip keeps folder fields, paths start empty")
	_expect(restored.projects[outside].outside_of == "/tmp/x/game", "round trip keeps outside_of")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)
