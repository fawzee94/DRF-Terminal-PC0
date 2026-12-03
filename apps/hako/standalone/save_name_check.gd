extends SceneTree

# godot --headless --path . --script res://standalone/save_name_check.gd
# StandaloneEditor.name_problem: empty, "/" and taken names are refused.

var failures : int = 0


func _initialize() -> void:
	var dir : String = ProjectSettings.globalize_path("res://standalone")
	_expect(StandaloneEditor.name_problem(dir, "") != "", "empty accepted")
	_expect(StandaloneEditor.name_problem(dir, "   ") != "", "blank accepted")
	_expect(StandaloneEditor.name_problem(dir, "a/b.txt") != "", "slash accepted")
	_expect(StandaloneEditor.name_problem(dir, "editor.gd") == "editor.gd already exists", "taken file: %s" % StandaloneEditor.name_problem(dir, "editor.gd"))
	_expect(StandaloneEditor.name_problem(dir.get_base_dir(), "standalone") != "", "taken folder accepted")
	_expect(StandaloneEditor.name_problem(dir, "brand_new_name.txt") == "", "fresh name refused")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
