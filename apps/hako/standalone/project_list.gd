class_name ProjectList
extends RefCounted

# Groups the open documents into projects. Each project is a dictionary:
# {"name": String, "paths": Array of ids, "active": String}.
# A folder project also has "root" (its folder), "show_hidden",
# "hide_extensions", "hidden_extensions" and "open_folders". The ordinary
# project that takes a folder project's outside files has "outside_of"
# (that root). The list always holds at least one project.

# regular variables
var projects : Array[Dictionary] = [_new_project("")]
var current : int = 0

# static methods

# Rebuilds the projects from saved data; paths and actives start empty
# and are added back as their files reopen.
static func from_data(data : Array) -> ProjectList:
	var list : ProjectList = ProjectList.new()
	if data.is_empty():
		return list

	list.projects.clear()
	for saved : Dictionary in data:
		var project : Dictionary = saved.duplicate(true)
		# saved keys win, except the files, which reopen one by one
		project.merge(_new_project(""))
		project.paths = []
		project.active = ""
		list.projects.append(project)
	return list


static func is_folder(project : Dictionary) -> bool:
	return project.has("root")


# "uid .Import, .uid" → [".uid", ".import"]
static func parse_extensions(text : String) -> Array[String]:
	var extensions : Array[String] = []
	for word : String in text.replace(",", " ").split(" ", false):
		var extension : String = "." + word.to_lower().trim_prefix(".")
		if extension != "." and not extension in extensions:
			extensions.append(extension)
	return extensions


# The name a project gets from its files: their common folder's name.
static func name_for(paths : Array) -> String:
	var files : Array[String] = []
	files.assign(paths.filter(func(path): return path.is_absolute_path()))
	if files.is_empty():
		return ""

	var dir : String = OpenFilesTree.common_dir(files)
	return dir.get_file() if dir != "/" else "/"


# regular methods

func to_data() -> Array:
	return projects.duplicate(true)


func add() -> int:
	projects.append(_new_project(""))
	return projects.size() - 1


func add_folder(root : String) -> int:
	var project : Dictionary = _new_project(root.get_file() if root != "/" else "/")
	project.merge({"root": root, "show_hidden": false, "hide_extensions": true, "hidden_extensions": [], "open_folders": []})
	projects.append(project)
	return projects.size() - 1


# The folder project with this root, -1 if none.
func folder_project(root : String) -> int:
	for index : int in projects.size():
		if projects[index].get("root", "").simplify_path() == root.simplify_path():
			return index
	return -1


# The ordinary project that takes the files opened from outside `root`.
func add_outside(root : String) -> int:
	var project : Dictionary = _new_project("")
	project.outside_of = root
	projects.append(project)
	return projects.size() - 1


# Which project a newly opened file joins: where it's already open, else
# the folder project whose root holds it (deepest root wins), else the
# current project; a folder project hands outside files to its outside
# project, -1 when that doesn't exist yet.
func project_for(path : String) -> int:
	if owner_of(path) != -1:
		return owner_of(path)

	var best : int = -1
	for index : int in projects.size():
		var root : String = projects[index].get("root", "")
		if not root.is_empty() and _is_inside(path, root) and (best == -1 or root.length() > projects[best].root.length()):
			best = index
	if best != -1:
		return best

	if not is_folder(projects[current]):
		return current
	for index : int in projects.size():
		if projects[index].get("outside_of", "") == projects[current].root:
			return index
	return -1


# Arrays are copied: the caller's array stays theirs.
func set_option(index : int, key : String, value : Variant) -> void:
	projects[index][key] = value.duplicate() if value is Array else value


func remove(index : int) -> void:
	projects.remove_at(index)
	if projects.is_empty():
		projects.append(_new_project(""))
	if index < current or current >= projects.size():
		current = max(current - 1, 0)


func owner_of(path : String) -> int:
	for index : int in projects.size():
		if path in projects[index].paths:
			return index
	return -1


func add_path(path : String) -> void:
	var project : Dictionary = projects[current]
	project.paths.append(path)
	if project.name.is_empty():
		project.name = name_for([path])


func remove_path(path : String) -> void:
	var index : int = owner_of(path)
	if index == -1:
		return

	projects[index].paths.erase(path)
	if projects[index].active == path:
		projects[index].active = ""


# a moved file keeps its place in its project
func rename_path(old : String, new : String) -> void:
	var index : int = owner_of(old)
	if index == -1:
		return
	var paths_of : Array = projects[index].paths
	paths_of[paths_of.find(old)] = new
	if projects[index].active == old:
		projects[index].active = new


func set_active(path : String) -> void:
	var index : int = owner_of(path)
	if index != -1:
		projects[index].active = path


func rename(index : int, new_name : String) -> void:
	projects[index].name = new_name


func paths() -> Array[String]:
	var result : Array[String] = []
	result.assign(projects[current].paths)
	return result


func active() -> String:
	return projects[current].active


# private methods

static func _new_project(project_name : String) -> Dictionary:
	return {"name": project_name, "paths": [], "active": ""}


static func _is_inside(path : String, root : String) -> bool:
	return path.begins_with(root.trim_suffix("/") + "/")
