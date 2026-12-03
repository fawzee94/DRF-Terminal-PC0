extends SceneTree

# godot --headless --path . --script res://standalone/untitled_drop_check.gd
# An Untitled doc dropped on a folder, or on a file, names that folder.
# Anything else is refused.

var failures : int = 0
var dropped : Array = []


func _initialize() -> void:
	var tree : OpenFilesTree = OpenFilesTree.new()
	tree.size = Vector2(300, 400)
	root.add_child(tree)
	tree.set_paths(["/a/x.txt", "/a/b/y.txt"] as Array[String])
	tree.untitled_dropped.connect(func(id, dir): dropped.append([id, dir]))
	await process_frame

	var inner : AnimatedTree = tree._tree
	var data : Dictionary = {"untitled": "Untitled 1"}
	_expect(inner._row_can_drop(Vector2.ZERO, data, inner._rows["/a/b/"]), "folder refused")
	_expect(not inner._row_can_drop(Vector2.ZERO, {"other": 1}, inner._rows["/a/b/"]), "other data accepted")
	inner._row_drop(Vector2.ZERO, data, inner._rows["/a/b/"])
	inner._row_drop(Vector2.ZERO, data, inner._rows["/a/x.txt"])
	_expect(dropped == [["Untitled 1", "/a/b"], ["Untitled 1", "/a"]], "dropped %s" % [dropped])

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
