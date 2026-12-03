class_name FileOps
extends RefCounted

# Files and folders on disk: the name a copy gets, where a paste lands,
# where a moved path ends up, copying a folder, the trash. Paths are
# absolute; folders without a trailing "/" unless said otherwise.

# static methods

# "a.md" -> "a copy.md", then "a copy 2.md"…: the first not in `taken`.
# A folder, or a dot file like .bashrc, has no extension to keep last.
static func copy_name(name : String, is_folder : bool, taken : Array) -> String:
	var parts : PackedStringArray = split_name(name, is_folder)
	var stem : String = parts[0]
	var extension : String = "." + parts[1] if not parts[1].is_empty() else ""
	var candidate : String = stem + " copy" + extension
	var count : int = 2
	while candidate in taken:
		candidate = "%s copy %d%s" % [stem, count, extension]
		count += 1
	return candidate


# [stem, extension without its dot]: "a.tar.gz" -> ["a.tar", "gz"]. A
# folder, or a dot file like .bashrc, is all stem.
static func split_name(name : String, is_folder : bool) -> PackedStringArray:
	if is_folder or name.rfind(".") <= 0:
		return [name, ""]
	return [name.get_basename(), name.get_extension()]


# The file name with its extension swapped; "" drops it.
static func with_extension(name : String, extension : String) -> String:
	var stem : String = split_name(name, false)[0]
	return stem + "." + extension if not extension.is_empty() else stem


# Where `path` is after `old` (a file or folder) moved to `new`.
static func moved_path(path : String, old : String, new : String) -> String:
	if path == old:
		return new
	if is_inside(path, old):
		return new + path.substr(old.length())
	return path


static func is_inside(path : String, folder : String) -> bool:
	return path == folder or path.begins_with(folder + "/")


# [source, destination] pairs for pasting `sources` (tree keys: folders
# end in "/") into `dir`, whose names are `taken`. A clash gets a copy
# name; a folder into itself is skipped; a cut pasted where it is, too.
static func paste_plan(sources : Array, dir : String, taken : Array, is_cut : bool) -> Array[Array]:
	var plan : Array[Array] = []
	# names this paste hands out count as taken for the next source
	var used : Array = taken.duplicate()
	for key : String in sources:
		var is_folder : bool = key.ends_with("/")
		var source : String = key.trim_suffix("/")
		if is_folder and is_inside(dir, source):
			continue
		if is_cut and source.get_base_dir() == dir:
			continue
		var name : String = source.get_file()
		if name in used:
			name = copy_name(name, is_folder, used)
		used.append(name)
		plan.append([source, dir.path_join(name)])
	return plan


# Copies a file, or a folder with everything in it (hidden files too).
static func copy_tree(source : String, destination : String) -> Error:
	if not DirAccess.dir_exists_absolute(source):
		return DirAccess.copy_absolute(source, destination)
	var error : Error = DirAccess.make_dir_absolute(destination)
	for name : String in names_in(source):
		if error != OK:
			break
		error = copy_tree(source.path_join(name), destination.path_join(name))
	return error


# Moves a file or folder (a rename when it stays in its folder).
# The folders on the way to `dir` that don't exist yet, outermost first:
# "/a/b/c" with only "/a" on disk -> ["/a/b", "/a/b/c"].
static func missing_folders(dir : String) -> Array[String]:
	var missing : Array[String] = []
	while not dir.is_empty() and dir != "/" and not DirAccess.dir_exists_absolute(dir):
		missing.push_front(dir)
		dir = dir.get_base_dir()
	return missing


static func move(source : String, destination : String) -> Error:
	return DirAccess.rename_absolute(source, destination)


# To the system trash: recoverable from the file manager. The trash only
# takes system paths, so a user:// path is turned into one first.
static func trash(path : String) -> Error:
	return OS.move_to_trash(ProjectSettings.globalize_path(path))


# Every name in a folder, hidden ones too, sorted.
static func names_in(dir : String) -> Array[String]:
	var access : DirAccess = DirAccess.open(dir)
	var names : Array[String] = []
	if access == null:
		return names
	access.include_hidden = true
	names.append_array(access.get_directories())
	names.append_array(access.get_files())
	names.sort()
	return names
