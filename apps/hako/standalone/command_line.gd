class_name CommandLine
extends RefCounted

# Paths given on the command line: `textblocks notes.md ~/notes` in the
# exported app, `godot --path … -- notes.md` from the source (Godot only
# hands over what follows `--` there).

# static methods

# the paths this run was started with, absolute
static func paths() -> Array[String]:
	var args : PackedStringArray = OS.get_cmdline_user_args()
	# exported, plain arguments are ours too (in the editor they're Godot's)
	if OS.has_feature("template"):
		args.append_array(OS.get_cmdline_args())
	# --path moves Godot into the project: the shell's folder is in PWD
	return absolute_paths(args, OS.get_environment("PWD"))


# Relative paths joined to `cwd`, "." and ".." folded; flags (-x, --x)
# and Godot's own res:// / user:// paths skipped.
static func absolute_paths(args : PackedStringArray, cwd : String) -> Array[String]:
	var found : Array[String] = []
	for arg : String in args:
		if arg.is_empty() or arg.begins_with("-") or "://" in arg:
			continue
		var path : String = arg if arg.is_absolute_path() else cwd.path_join(arg)
		found.append(path.simplify_path())
	return found
