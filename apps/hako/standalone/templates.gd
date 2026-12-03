class_name Templates
extends RefCounted

# Named texts kept as plain files in one folder: a template's name is its
# file name, extension included (it gives new documents their syntax).
# The folder is handed in; FOLDER is this app's.

# constants
const FOLDER : String = "user://templates"

# static methods

# Hidden files skipped, natural order.
static func names(dir : String) -> Array[String]:
	var found : Array[String] = []
	# no folder yet (nothing saved): no templates, and no error printed
	if not DirAccess.dir_exists_absolute(dir):
		return found
	found.assign(Array(DirAccess.get_files_at(dir)).filter(func(name : String) -> bool: return not name.begins_with(".")))
	found.sort_custom(func(a : String, b : String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return found


static func text_of(dir : String, name : String) -> String:
	return FileAccess.get_file_as_string(dir.path_join(name))


static func exists(dir : String, name : String) -> bool:
	return FileAccess.file_exists(dir.path_join(name))


# Makes the folder the first time; replaces a template of the same name.
static func save(dir : String, name : String, text : String) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	var file : FileAccess = FileAccess.open(dir.path_join(name), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	return OK


# Why this can't be a template name, or "" when it can.
static func name_problem(name : String) -> String:
	if name.strip_edges().is_empty():
		return "Type a name"
	if "/" in name:
		return "No / in the name"
	# a dot file would be hidden from the list
	if name.begins_with("."):
		return "Can't start with a dot"
	return ""
