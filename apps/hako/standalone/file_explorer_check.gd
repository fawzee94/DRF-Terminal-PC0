extends SceneTree

# godot --headless --path . --script res://standalone/file_explorer_check.gd
# The Open view's explorer on AnimatedTree: entries (folders first,
# natural order, hidden shown, broken symlinks left out, unreadable
# folder empty), big folders in pages of 300 with a "more" row, reveal
# past a page, clicks / multi-select / Enter, choosing a folder.
# Temp folder under the cache dir, deleted at the end.

var failures : int = 0
var base : String


func _initialize() -> void:
	base = OS.get_cache_dir().path_join("file_explorer_check_%d" % Time.get_ticks_usec())
	for i : int in 650:
		_touch("big/f%03d.txt" % i)
	for i : int in 300:
		_touch("exact/e%03d.txt" % i)
	_touch("sub/a.txt")
	_touch(".hidden.txt")
	_touch("B.txt")
	DirAccess.make_dir_recursive_absolute(base.path_join("locked"))
	DirAccess.open(base).create_link(base.path_join("nowhere"), base.path_join("dead"))
	OS.execute("chmod", ["000", base.path_join("locked")])

	DirAccess.make_dir_recursive_absolute(base.path_join(".git"))
	_expect(FileExplorer.entries(base, false, true) == [[".git", true], ["big", true], ["exact", true], ["locked", true], ["sub", true], [".hidden.txt", false], ["B.txt", false]], "entries: folders first, natural order, hidden shown, broken link out %s" % [FileExplorer.entries(base, false, true)])
	_expect(FileExplorer.entries(base, false, false) == [["big", true], ["exact", true], ["locked", true], ["sub", true], ["B.txt", false]], "hidden off: no dot-files or dot-folders")
	_expect(FileExplorer.entries(base, true, false) == [["big", true], ["exact", true], ["locked", true], ["sub", true]], "folders only")
	_expect(FileExplorer.entries(base.path_join("locked"), false, true) == [], "unreadable folder: empty")

	var explorer : FileExplorer = FileExplorer.new()
	explorer.size = Vector2(300, 600)
	explorer.show_hidden = true
	root.add_child(explorer)
	await process_frame
	var tree : AnimatedTree = explorer._tree
	var events : Array = []
	explorer.files_activated.connect(func(paths : Array[String]) -> void: events.append(["files", paths]))
	explorer.folder_activated.connect(func(path : String) -> void: events.append(["folder", path]))

	explorer.set_root(base)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	var root_key : String = base + "/"
	var big : String = base.path_join("big") + "/"
	_expect(tree.is_open(root_key) and tree.has_row(big) and not tree.is_open(big), "root open, big/ closed")

	tree.set_open(big, true, false)
	var more : String = big + FileExplorer.MORE
	_expect(tree.children_of(big).size() == 301 and tree.children_of(big)[300] == more, "first page: 300 + a more row")
	_expect(tree._rows[more]._name.text.contains("350 more"), "more row counts what's left: %s" % tree._rows[more]._name.text)
	_expect(tree._rows[more]._name.theme_type_variation == &"TreeHintLabel", "more row is a hint")
	tree._on_row_gui_input(_click(), tree._rows[more])
	_expect(tree.children_of(big).size() == 601 and tree._rows[more]._name.text.contains("50 more"), "click: next page")
	tree._on_row_gui_input(_click(), tree._rows[more])
	var children : Array[String] = tree.children_of(big)
	_expect(children.size() == 650 and not more in children and children.back() == base.path_join("big/f649.txt"), "last page: no more row, nothing twice")
	_expect(events.is_empty(), "loading more opens nothing")
	explorer.set_root(base)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	tree.set_open(big, true, false)
	tree._on_row_gui_input(_click(), tree._rows[more])
	tree._on_row_gui_input(_click(false, false, true), tree._rows[base.path_join("big/f300.txt")])
	_expect(events.is_empty(), "double-click on the more row: the second press doesn't open the row that slid in %s" % [events])

	var exact : String = base.path_join("exact") + "/"
	tree.set_open(exact, true, false)
	_expect(tree.children_of(exact).size() == 300 and not tree.has_row(exact + FileExplorer.MORE), "exactly 300: no more row")
	tree.set_open(base.path_join("locked") + "/", true, false)
	_expect(tree.children_of(base.path_join("locked") + "/").is_empty(), "unreadable folder opens empty")

	explorer.set_root(base)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	var far : String = base.path_join("big/f640.txt")
	explorer.reveal(far)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(tree.has_row(far) and tree.selected() == [far], "reveal past two pages: loaded and selected")
	var earlier : String = big + FileExplorer.EARLIER
	var shown : Array[String] = tree.children_of(big)
	_expect(shown.size() == 51 and shown[0] == earlier and shown[1] == base.path_join("big/f600.txt") and shown.back() == base.path_join("big/f649.txt"), "only the file's page: an earlier row, f600…f649 (%d rows)" % shown.size())
	_expect(tree._rows[earlier]._name.text.begins_with("600 earlier") and tree._rows[earlier]._name.theme_type_variation == &"TreeHintLabel", "earlier row: a hint counting what's above: %s" % tree._rows[earlier]._name.text)
	tree._on_row_gui_input(_click(), tree._rows[earlier])
	shown = tree.children_of(big)
	_expect(shown.size() == 351 and shown[0] == earlier and shown[1] == base.path_join("big/f300.txt") and tree._rows[earlier]._name.text.begins_with("300 earlier"), "click: the page above slides in")
	tree._on_row_gui_input(_click(), tree._rows[earlier])
	shown = tree.children_of(big)
	_expect(shown.size() == 650 and shown[0] == base.path_join("big/f000.txt") and not tree.has_row(earlier), "first page loaded: no earlier row")
	explorer.set_root(base)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	tree.set_open(big, true, false)
	explorer.reveal(far)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	shown = tree.children_of(big)
	_expect(shown.size() == 51 and tree.selected() == [far], "folder already on its first page: jumps to the file's page instead (%d rows)" % shown.size())
	explorer.reveal(base.path_join("big/f010.txt"))
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(tree.selected() == [base.path_join("big/f010.txt")] and tree.has_row(big + FileExplorer.MORE) and not tree.has_row(earlier), "and back to the first page")

	var a : String = base.path_join("big/f001.txt")
	var b : String = base.path_join("big/f002.txt")
	tree._on_row_gui_input(_click(), tree._rows[a])
	_expect(events.is_empty() and tree.selected() == [a], "plain click selects only")
	tree._on_row_gui_input(_click(true), tree._rows[b])
	tree.grab_focus()
	tree._gui_input(_enter())
	_expect(events == [["files", [a, b]]], "Ctrl-click two, Enter opens both %s" % [events])

	events.clear()
	explorer.set_root(base)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	tree.set_open(big, true, false)
	tree._on_row_gui_input(_click(), tree._rows[base.path_join("big/f299.txt")])
	tree._on_row_gui_input(_click(false, true), tree._rows[big + FileExplorer.MORE])
	tree._gui_input(_enter())
	var opened : Array = events.filter(func(event : Array) -> bool: return event[0] == "files")
	_expect(opened.size() == 1 and not opened[0][1].has(big + FileExplorer.MORE) and opened[0][1].has(base.path_join("big/f299.txt")), "Shift range over the more row: it isn't opened %s" % [opened])

	events.clear()
	explorer.folders_only = true
	explorer.set_root(base)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	tree.set_open(base.path_join("sub") + "/", true, false)
	_expect(tree.children_of(base.path_join("sub") + "/").is_empty() and not tree.has_row(base.path_join("B.txt")), "folders only: no file rows")
	tree._on_row_gui_input(_click(), tree._rows[base.path_join("sub") + "/"])
	tree._on_row_gui_input(_click(false, false, true), tree._rows[base.path_join("sub") + "/"])
	_expect(events == [["folder", base.path_join("sub")]], "double-click a folder picks it %s" % [events])

	OS.execute("chmod", ["755", base.path_join("locked")])
	OS.execute("rm", ["-r", base])
	print("FAILURES: %d" % failures)
	quit()


func _touch(relative : String) -> void:
	var path : String = base.path_join(relative)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string("x\n")


func _click(ctrl : bool = false, shift : bool = false, double : bool = false) -> InputEventMouseButton:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.double_click = double
	return event


func _enter() -> InputEventKey:
	var event : InputEventKey = InputEventKey.new()
	event.keycode = KEY_ENTER
	event.pressed = true
	return event


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)
