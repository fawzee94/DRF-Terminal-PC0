extends SceneTree

# godot --headless --path . --script res://standalone/file_ops_check.gd
# FileOps: copy names, moved paths, where a paste lands, and copying a
# folder on disk (in a temp folder under user://, removed after).

var failures : int = 0


func _initialize() -> void:
	_expect(FileOps.copy_name("a.md", false, []) == "a copy.md", "a.md -> a copy.md")
	_expect(FileOps.copy_name("a.md", false, ["a copy.md"]) == "a copy 2.md", "then a copy 2.md")
	_expect(FileOps.copy_name("a.md", false, ["a copy.md", "a copy 2.md"]) == "a copy 3.md", "then a copy 3.md")
	_expect(FileOps.copy_name("Makefile", false, []) == "Makefile copy", "no extension")
	_expect(FileOps.copy_name(".bashrc", false, []) == ".bashrc copy", "dot file: the dot isn't an extension")
	_expect(FileOps.copy_name("v1.2", true, []) == "v1.2 copy", "folder: no extension")
	_expect(FileOps.copy_name("a.tar.gz", false, []) == "a.tar copy.gz", "last extension only: %s" % FileOps.copy_name("a.tar.gz", false, []))

	_expect(FileOps.moved_path("/p/a.md", "/p/a.md", "/q/b.md") == "/q/b.md", "moved: the file itself")
	_expect(FileOps.moved_path("/p/src/x.gd", "/p/src", "/p/lib") == "/p/lib/x.gd", "moved: under a folder")
	_expect(FileOps.moved_path("/p/srcs/x.gd", "/p/src", "/p/lib") == "/p/srcs/x.gd", "moved: a name that only starts the same")
	_expect(FileOps.is_inside("/p/src/x", "/p/src") and FileOps.is_inside("/p/src", "/p/src") and not FileOps.is_inside("/p/srcs", "/p/src"), "is_inside")

	# paste: sources are tree keys, folders end in "/"
	var plan : Array[Array] = FileOps.paste_plan(["/p/a.md", "/p/src/"], "/q", ["a.md"], false)
	_expect(plan == [["/p/a.md", "/q/a copy.md"], ["/p/src", "/q/src"]], "copy: clash auto-named: %s" % [plan])
	plan = FileOps.paste_plan(["/p/a.md", "/p/b.md"], "/p", ["a.md", "b.md"], false)
	_expect(plan == [["/p/a.md", "/p/a copy.md"], ["/p/b.md", "/p/b copy.md"]], "copy into the same folder: duplicates: %s" % [plan])
	plan = FileOps.paste_plan(["/p/a.md", "/p/a.txt"], "/q", ["a copy.md"], false)
	_expect(plan == [["/p/a.md", "/q/a.md"], ["/p/a.txt", "/q/a.txt"]], "no clash, names kept: %s" % [plan])
	plan = FileOps.paste_plan(["/p/x/a.md", "/p/y/a.md"], "/q", [], false)
	_expect(plan == [["/p/x/a.md", "/q/a.md"], ["/p/y/a.md", "/q/a copy.md"]], "two of one name: the second auto-named: %s" % [plan])
	plan = FileOps.paste_plan(["/p/src/", "/p/a.md"], "/p/src/inner", [], true)
	_expect(plan == [["/p/a.md", "/p/src/inner/a.md"]], "a folder into itself is skipped: %s" % [plan])
	plan = FileOps.paste_plan(["/p/a.md"], "/p", ["a.md"], true)
	_expect(plan.is_empty(), "cut pasted where it is: nothing to do: %s" % [plan])

	_disk_part()
	print("FAILURES: %d" % failures)
	quit()


func _disk_part() -> void:
	var root : String = ProjectSettings.globalize_path("user://file_ops_check")
	_remove_tree(root)
	DirAccess.make_dir_recursive_absolute(root.path_join("src/inner"))
	_write(root.path_join("src/a.gd"), "a")
	_write(root.path_join("src/.hidden"), "h")
	_write(root.path_join("src/inner/b.gd"), "b")
	_expect(FileOps.copy_tree(root.path_join("src"), root.path_join("src copy")) == OK, "copy_tree OK")
	_expect(FileAccess.get_file_as_string(root.path_join("src copy/a.gd")) == "a" and FileAccess.get_file_as_string(root.path_join("src copy/.hidden")) == "h" and FileAccess.get_file_as_string(root.path_join("src copy/inner/b.gd")) == "b", "folder copied, hidden and nested files too")
	_expect(FileOps.copy_tree(root.path_join("src/a.gd"), root.path_join("a2.gd")) == OK and FileAccess.get_file_as_string(root.path_join("a2.gd")) == "a", "a file copied")
	_expect(FileOps.names_in(root) == ["a2.gd", "src", "src copy"], "names_in: %s" % [FileOps.names_in(root)])
	_remove_tree(root)


func _write(path : String, text : String) -> void:
	var file : FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_tree(path : String) -> void:
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for name : String in dir.get_directories():
		_remove_tree(path.path_join(name))
	for name : String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
