extends SceneTree

# godot --headless --path . --script res://standalone/open_files_tree_check.gd
# The open files tree on AnimatedTree: layout (common parent as root,
# compact folders, folders first, sorted), collapsed folders remembered
# in layout.cfg across rebuilds / filtering, clicks, middle-clicks,
# first_file, reveal, unsaved look, forget_closed, folder tooltips.
# With animate: opened / closed files (and folders with them) slide; a
# new root or a collapsed folder doesn't.
# Writes user://layout.cfg: it's put back at the end.

const LAYOUT : String = "user://layout.cfg"
const X : String = "/a/x.txt"
const Y : String = "/a/b/c/y.txt"
const Z : String = "/a/b/c/z.txt"
const W : String = "/a/w/x.txt"

var failures : int = 0


func _initialize() -> void:
	var backup : PackedByteArray = FileAccess.get_file_as_bytes(LAYOUT)
	DirAccess.remove_absolute(LAYOUT)
	var paths : Array[String] = [X, Y, Z, W]

	var rows : Array = OpenFilesTree.layout(paths).map(func(row : Dictionary) -> Array: return [row.key, row.parent, row.label])
	_expect(rows == [["/a/", "", "a"], ["/a/b/c/", "/a/", "b/c"], [Y, "/a/b/c/", "y.txt"], [Z, "/a/b/c/", "z.txt"], ["/a/w/", "/a/", "w"], [W, "/a/w/", "x.txt"], [X, "/a/", "x.txt"]], "layout: root, compact folder, folders first, sorted %s" % [rows])

	var tree : OpenFilesTree = OpenFilesTree.new()
	tree.size = Vector2(300, 400)
	root.add_child(tree)
	await process_frame
	var events : Array = []
	tree.file_selected.connect(func(path : String) -> void: events.append(["selected", path]))
	tree.file_close_requested.connect(func(path : String) -> void: events.append(["close", path]))
	tree.files_close_requested.connect(func(list : Array[String]) -> void: events.append(["close all", list]))
	tree.set_paths(paths)
	var inner : AnimatedTree = tree._tree
	_expect(inner.has_row(W) and inner.has_row(X) and inner.is_open("/a/b/c/"), "built, folders open, same-name files distinct")
	_expect(inner._rows["/a/b/c/"].tooltip_text == "/a/b/c", "folder tooltip is its path")

	inner.set_open("/a/b/c/", false, false)
	_expect(_saved_collapsed() == ["/a/b/c"], "collapsing saves it")
	tree.set_paths([X] as Array[String])
	tree.set_paths(paths)
	_expect(not inner.is_open("/a/b/c/") and inner.is_open("/a/w/"), "filtered and back: still collapsed")

	inner._on_row_gui_input(_click(), inner._rows[W])
	inner._on_row_gui_input(_click(MOUSE_BUTTON_MIDDLE), inner._rows["/a/b/c/"])
	inner._on_row_gui_input(_click(MOUSE_BUTTON_MIDDLE), inner._rows[X])
	_expect(events == [["selected", W], ["close all", [Y, Z]], ["close", X]], "click switches, middle-click closes %s" % [events])
	_expect(tree.first_file() == Y, "first file")

	tree.reveal(Y)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(inner.is_open("/a/b/c/") and inner.selected() == [Y] and _saved_collapsed() == [], "reveal opens and selects, remembered open")
	_expect(events.size() == 3, "reveal doesn't count as a click")
	tree.reveal("Untitled-1")
	_expect(inner.selected() == [], "a document with no row clears the highlight")
	inner.select(W)
	inner.grab_focus()
	var enter : InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	inner._gui_input(enter)
	_expect(events.back() == ["selected", W], "Enter switches to the selected file %s" % [events.back()])
	events.pop_back()

	tree.mark_unsaved([Y] as Array[String])
	_expect(inner._rows[Y]._name.theme_type_variation == &"UnsavedTreeRowLabel", "unsaved look")
	tree.mark_unsaved([] as Array[String])
	_expect(inner._rows[Y]._name.theme_type_variation == &"TreeRowLabel", "unsaved look off")

	inner.set_open("/a/b/c/", false, false)
	tree.forget_closed([X] as Array[String])
	_expect(_saved_collapsed() == [], "forget_closed drops folders with no open file")

	await _check_slides(tree)

	if backup.is_empty():
		DirAccess.remove_absolute(LAYOUT)
	else:
		FileAccess.open(LAYOUT, FileAccess.WRITE).store_buffer(backup)
	print("FAILURES: %d" % failures)
	quit()


func _check_slides(tree : OpenFilesTree) -> void:
	var inner : AnimatedTree = tree._tree
	var paths : Array[String] = [X, Y, Z, W]
	tree.set_paths(paths)
	inner.set_open("/a/b/c/", true, false)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	var v : String = "/a/b/c/v.txt"
	tree.set_paths(paths + ([v] as Array[String]), true)
	_expect(inner.has_row(v) and inner._blocks[v].is_sliding() and not inner._blocks[Y].is_sliding(), "opened file slides in, others stay")
	tree.reveal(v)
	_expect(inner.selected() == [v], "reveal of a row still sliding in")
	await create_timer(Reveal.SECONDS + 0.05).timeout

	var w_block : Reveal = inner._blocks["/a/w/"]
	tree.set_paths([X, Y, Z, v] as Array[String], true)
	_expect(not inner.has_row(W) and not inner.has_row("/a/w/") and w_block.is_sliding(), "last file of a folder closed: the folder slides out with it")
	await create_timer(Reveal.SECONDS + 0.05).timeout

	var k : String = "/a/b/k.txt"
	tree.set_paths([X, Y, Z, v, k] as Array[String], true)
	_expect(inner.has_row("/a/b/") and inner.children_of("/a/b/") == ["/a/b/c/", k] and inner._rows["/a/b/c/"]._name.text == "c", "compact folder splits: b, then c inside %s" % [inner.children_of("/a/b/")])
	await create_timer(Reveal.SECONDS + 0.05).timeout

	inner.set_open("/a/b/c/", false, false)
	var u : String = "/a/b/c/u.txt"
	tree.set_paths([X, Y, Z, v, k, u] as Array[String], true)
	_expect(inner.has_row(u) and not inner._blocks[u].is_sliding() and not inner.is_open("/a/b/c/"), "file under a collapsed folder: added quietly, folder stays shut")

	tree.set_paths([X, "/elsewhere/q.txt"] as Array[String], true)
	var sliding : bool = inner._blocks.values().any(func(block : Reveal) -> bool: return block.is_sliding())
	_expect(inner.has_row("/elsewhere/q.txt") and not sliding, "new root: rebuilt at once")
	await create_timer(Reveal.SECONDS + 0.05).timeout


func _saved_collapsed() -> Array:
	var config : ConfigFile = ConfigFile.new()
	config.load(LAYOUT)
	return config.get_value("open_files", "collapsed", [])


func _click(button : MouseButton = MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)
