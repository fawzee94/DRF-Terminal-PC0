extends SceneTree

# godot --headless --path . --script res://standalone/folder_panel_check.gd
# FolderPanel on a temp folder: the visibility rule, listing order, lazy
# folders, open files (icon, kept row while hidden), filters keeping open
# folders, clicks, middle-click on a folder, reveal into unlisted
# folders, unsaved look, Untitled drops. Live updates from disk
# (check_now). The filter searches the whole folder in the background.
# The temp folder is deleted.

var failures : int = 0
var base : String
var panel : FolderPanel


func _initialize() -> void:
	base = OS.get_cache_dir().path_join("folder_panel_check_%d" % Time.get_ticks_usec())
	for path : String in [".hidden/h.txt", ".env", "a.gd", "a.gd.uid", "B.txt", "README", "sub/c.gd", "sub/deep/d.gd"]:
		DirAccess.make_dir_recursive_absolute(base.path_join(path).get_base_dir())
		FileAccess.open(base.path_join(path), FileAccess.WRITE).store_string("x\n")

	var project : Dictionary = {"name": "game", "paths": [], "active": "", "root": base, "show_hidden": false, "hide_extensions": true, "hidden_extensions": [".uid"], "open_folders": []}
	_check_rule(project)
	panel = FolderPanel.new()
	panel.custom_minimum_size = Vector2(300, 400)
	root.add_child(panel)
	await process_frame
	await _check_panel(project)
	await _check_filter(project)
	await _check_hidden_open(project)
	await _check_live(project)

	_remove_tree(base)
	print("FAILURES: %d" % failures)
	quit()


func _check_rule(project : Dictionary) -> void:
	_expect(not FolderPanel.is_shown(".env", project) and FolderPanel.is_shown("README", project), "dot-names hidden by default, no extension shown")
	_expect(not FolderPanel.is_shown("a.gd.uid", project) and not FolderPanel.is_shown("x.UID", project), "listed extension hidden, any case, last dot")
	var shown : Dictionary = project.duplicate(true)
	shown.show_hidden = true
	shown.hide_extensions = false
	_expect(FolderPanel.is_shown(".env", shown) and FolderPanel.is_shown("a.gd.uid", shown), "both ticks off: everything")
	_expect(FolderPanel.listing(base, project) == [["sub", true], ["a.gd", false], ["B.txt", false], ["README", false]], "listing: folders first, natural order %s" % [FolderPanel.listing(base, project)])


func _check_panel(project : Dictionary) -> void:
	var tree : AnimatedTree = panel._tree
	var events : Array = []
	for name : String in ["file_clicked", "files_activated", "file_close_requested", "files_close_requested", "open_folders_changed", "untitled_dropped"]:
		panel.connect(name, func(a : Variant = null, b : Variant = null) -> void: events.append([name, a, b]))

	var root_key : String = base + "/"
	var sub : String = base.path_join("sub") + "/"
	panel.show_project(project, [])
	await process_frame
	_expect(tree.is_open(root_key) and tree.children_of(root_key) == [sub, base.path_join("a.gd"), base.path_join("B.txt"), base.path_join("README")], "root open, listed %s" % [tree.children_of(root_key)])
	_expect(not tree.is_open(sub) and tree.children_of(sub).is_empty() and events.is_empty(), "sub/ closed, not listed yet, no signals while building")

	tree.set_open(sub, true, false)
	_expect(tree.children_of(sub) == [base.path_join("sub/deep") + "/", base.path_join("sub/c.gd")], "opening lists lazily")
	_expect(events.back() == ["open_folders_changed", [root_key, sub], null], "open folders reported %s" % [events.back()])

	var uid : String = base.path_join("a.gd.uid")
	var c : String = base.path_join("sub/c.gd")
	panel.show_project(project, [uid, c])
	_expect(tree.has_row(uid) and tree.children_of(root_key).find(uid) == 2, "hidden open file keeps a row, in order")
	_expect(tree._rows[uid]._icon.text == FolderPanel.OPEN_GLYPH and tree._rows[c]._icon.text == FolderPanel.OPEN_GLYPH, "open icons")
	panel.show_project(project, [c])
	_expect(not tree.has_row(uid) and tree._rows.has(c), "closed hidden file: row gone")

	var changed : Dictionary = project.duplicate(true)
	changed.show_hidden = true
	panel.show_project(changed, [c])
	_expect(tree.has_row(base.path_join(".env")) and tree.is_open(sub) and tree._rows[c]._icon.text == FolderPanel.OPEN_GLYPH, "filter change: rebuilt, sub/ still open, icon kept")
	panel.show_project(project, [c])

	events.clear()
	panel._tree._on_row_gui_input(_click(), tree._rows[base.path_join("a.gd")])
	panel._tree._on_row_gui_input(_click(true), tree._rows[base.path_join("B.txt")])
	_expect(events == [["file_clicked", base.path_join("a.gd"), null]], "plain click opens, Ctrl-click doesn't %s" % [events])
	events.clear()
	panel._tree._on_row_gui_input(_click(false, MOUSE_BUTTON_MIDDLE), tree._rows[sub])
	panel._tree._on_row_gui_input(_click(false, MOUSE_BUTTON_MIDDLE), tree._rows[base.path_join("B.txt")])
	_expect(events == [["files_close_requested", [c], null]], "middle-click: folder closes its open files, a closed file nothing %s" % [events])

	var d : String = base.path_join("sub/deep/d.gd")
	panel.reveal(d)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(tree.selected() == [d], "reveal into a folder never listed")

	panel.mark_unsaved([c])
	_expect(tree._rows[c]._name.theme_type_variation == &"UnsavedTreeRowLabel", "unsaved look")
	panel.mark_unsaved([])
	_expect(tree._rows[c]._name.theme_type_variation == &"TreeRowLabel", "unsaved look off")
	panel.mark_unsaved([c])
	panel.show_project(project, [])
	_expect(tree._rows[c]._name.theme_type_variation == &"TreeRowLabel", "closing an unsaved file resets its look")
	panel.show_project(project, [c])

	events.clear()
	_expect(tree._row_can_drop(Vector2.ZERO, {"untitled": "Untitled-1"}, tree._rows[c]) and not tree._row_can_drop(Vector2.ZERO, "x", tree._rows[c]), "only Untitled docs drop")
	tree._row_drop(Vector2.ZERO, {"untitled": "Untitled-1"}, tree._rows[c])
	tree._row_drop(Vector2.ZERO, {"untitled": "Untitled-2"}, tree._rows[sub])
	_expect(events == [["untitled_dropped", "Untitled-1", base.path_join("sub")], ["untitled_dropped", "Untitled-2", base.path_join("sub")]], "drop on a file: its folder; on a folder: it %s" % [events])


func _check_filter(project : Dictionary) -> void:
	var tree : AnimatedTree = panel._tree
	var open_before : Array[String] = tree.open_folders()
	var d : String = base.path_join("sub/deep/d.gd")
	tree.set_open(base.path_join("sub/deep") + "/", false, false)
	tree.remove_row(base.path_join("sub/deep") + "/", false)
	tree.add_row(base.path_join("sub/deep") + "/", base.path_join("sub") + "/", "deep", true, 0, false)
	open_before = tree.open_folders()
	panel.filter("d.gd")
	await create_timer(FileSearch.DEBOUNCE_SECONDS + 0.3).timeout
	_expect(panel._results.visible and not tree.visible and panel.first_result() == d, "finds a file in a folder never listed: %s" % panel.first_result())
	var clicked : Array = []
	panel.file_clicked.connect(func(path : String) -> void: clicked.append(path), CONNECT_ONE_SHOT)
	panel._results.item_clicked.emit(0, Vector2.ZERO, MOUSE_BUTTON_LEFT)
	_expect(clicked == [d], "clicking a result opens it")
	panel.filter("uid")
	await create_timer(FileSearch.DEBOUNCE_SECONDS + 0.3).timeout
	_expect(panel.first_result() == "", "hidden extensions aren't found")
	panel.filter(".env")
	await create_timer(FileSearch.DEBOUNCE_SECONDS + 0.3).timeout
	_expect(panel.first_result() == "", "hidden files aren't found")
	panel.filter("")
	_expect(not panel._results.visible and tree.visible and tree.open_folders() == open_before, "empty filter: the tree is back as it was")


# An open file inside a hidden folder still gets its row (and the folder
# its own); revealing it doesn't error; the check keeps both.
func _check_hidden_open(project : Dictionary) -> void:
	var tree : AnimatedTree = panel._tree
	var h : String = base.path_join(".hidden/h.txt")
	var folder : String = base.path_join(".hidden") + "/"
	panel.show_project(project, [base.path_join("sub/c.gd"), h])
	_expect(tree.has_row(folder) and tree.has_row(h), "open file in a hidden folder: both rows")
	_expect(tree.children_of(base + "/").find(folder) == 0, "hidden folder sorted among folders %s" % [tree.children_of(base + "/")])
	panel.reveal(h)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(tree.selected() == [h], "revealed")
	panel.check_now()
	_expect(tree.has_row(folder) and tree.has_row(h), "the check keeps them")
	panel.show_project(project, [base.path_join("sub/c.gd")])
	panel.check_now()
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(not tree.has_row(folder) and not tree.has_row(h), "closed: both go")


# sub/ and sub/deep/ are open, sub/c.gd is open as a file
func _check_live(project : Dictionary) -> void:
	var tree : AnimatedTree = panel._tree
	var root_key : String = base + "/"
	var c : String = base.path_join("sub/c.gd")
	panel.show_project(project, [c])
	tree.set_open(base.path_join("sub/deep") + "/", false, false)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	var a_row : Control = tree._rows[base.path_join("a.gd")]

	FileAccess.open(base.path_join("new.gd"), FileAccess.WRITE).store_string("x\n")
	DirAccess.make_dir_absolute(base.path_join("newdir"))
	DirAccess.remove_absolute(base.path_join("B.txt"))
	FileAccess.open(base.path_join("sub/deep/later.gd"), FileAccess.WRITE).store_string("x\n")
	panel.check_now()
	var children : Array[String] = tree.children_of(root_key)
	_expect(children.find(base.path_join("newdir") + "/") == 0 and children.find(base.path_join("new.gd")) == children.find(base.path_join("a.gd")) + 1, "new file and folder in sorted places %s" % [children])
	_expect(not base.path_join("B.txt") in children, "deleted file's row gone")
	_expect(tree._rows[base.path_join("a.gd")] == a_row, "unchanged rows left alone")
	_expect(not tree.has_row(base.path_join("sub/deep/later.gd")), "closed folder not checked")
	tree.set_open(base.path_join("sub/deep") + "/", true, false)
	_expect(tree.has_row(base.path_join("sub/deep/later.gd")), "reopened folder is up to date at once")

	DirAccess.remove_absolute(c)
	panel.check_now()
	_expect(tree.has_row(c) and tree._rows[c]._name.theme_type_variation == &"DimLabel", "open file deleted: row kept, dimmed")
	panel.mark_unsaved([c])
	_expect(tree._rows[c]._name.theme_type_variation == &"DimLabel", "gone wins over unsaved")
	await create_timer(Reveal.SECONDS + 0.05).timeout

	_remove_tree(base)
	panel.check_now()
	panel.check_now()
	await create_timer(Reveal.SECONDS + 0.05).timeout
	_expect(tree.children_of("").is_empty(), "root gone: tree empty, no errors")


func _click(ctrl : bool = false, button : MouseButton = MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.ctrl_pressed = ctrl
	return event


func _remove_tree(dir : String) -> void:
	var access : DirAccess = DirAccess.open(dir)
	if access == null:
		return
	access.include_hidden = true
	for name : String in access.get_directories():
		_remove_tree(dir.path_join(name))
	for name : String in access.get_files():
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)
