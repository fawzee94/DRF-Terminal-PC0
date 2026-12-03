extends SceneTree

# godot --headless --path . --script res://standalone/file_menu_check.gd
# Right-click menus. Folder panel: Cut / Copy / Paste / Duplicate /
# Rename / Set extension / Close / Delete, greyed by what's selected;
# right-click on an unselected row selects it, on a selected one keeps
# the selection; a cut row is dimmed; each item asks for its action.
# Keys (Ctrl+X / C / V / D, F2, Delete) do the same while the tree has
# focus, greyed the same way.
# Open-files tree: Close only. The temp folder is deleted.

var failures : int = 0


func _initialize() -> void:
	_check_rules()
	await _check_folder_panel()
	await _check_open_files_tree()
	print("FAILURES: %d" % failures)
	quit()


func _check_rules() -> void:
	var root : String = "/p/"
	var none : Array[String] = []
	var state : Dictionary = FolderPanel.menu_state(["/p/a.md"], root, false, none)
	_expect(state[FolderPanel.MenuItem.CUT] and state[FolderPanel.MenuItem.COPY] and state[FolderPanel.MenuItem.DUPLICATE] and state[FolderPanel.MenuItem.RENAME] and state[FolderPanel.MenuItem.SET_EXTENSION] and state[FolderPanel.MenuItem.DELETE], "a file: all on")
	_expect(not state[FolderPanel.MenuItem.PASTE] and not state[FolderPanel.MenuItem.CLOSE], "nothing copied, nothing open: Paste, Close greyed")
	state = FolderPanel.menu_state(["/p/"], root, true, ["/p/a.md"])
	_expect(not state[FolderPanel.MenuItem.CUT] and not state[FolderPanel.MenuItem.COPY] and not state[FolderPanel.MenuItem.DUPLICATE] and not state[FolderPanel.MenuItem.RENAME] and not state[FolderPanel.MenuItem.DELETE], "the root: no cut / copy / duplicate / rename / delete")
	_expect(state[FolderPanel.MenuItem.PASTE] and state[FolderPanel.MenuItem.CLOSE], "the root: paste into it, close what's open under it")
	state = FolderPanel.menu_state(["/p/src/"], root, false, none)
	_expect(not state[FolderPanel.MenuItem.SET_EXTENSION] and state[FolderPanel.MenuItem.RENAME], "a folder: no extension, renamable")
	state = FolderPanel.menu_state(["/p/src/", "/p/a.md"], root, false, ["/p/a.md"])
	_expect(not state[FolderPanel.MenuItem.RENAME] and state[FolderPanel.MenuItem.SET_EXTENSION] and state[FolderPanel.MenuItem.CLOSE], "two rows: no rename; a file among them: extension; one open: close")


func _check_folder_panel() -> void:
	var base : String = OS.get_cache_dir().path_join("file_menu_check_%d" % Time.get_ticks_usec())
	for path : String in ["a.md", "b.md", "src/c.gd"]:
		DirAccess.make_dir_recursive_absolute(base.path_join(path).get_base_dir())
		FileAccess.open(base.path_join(path), FileAccess.WRITE).store_string("x\n")
	var project : Dictionary = {"name": "p", "paths": [], "active": "", "root": base, "show_hidden": false, "hide_extensions": false, "hidden_extensions": [], "open_folders": []}
	var panel : FolderPanel = FolderPanel.new()
	panel.custom_minimum_size = Vector2(300, 400)
	root.add_child(panel)
	await process_frame
	var open : Array[String] = [base.path_join("a.md")]
	panel.show_project(project, open)
	await process_frame
	var tree : AnimatedTree = panel._tree
	var a : String = base.path_join("a.md")
	var b : String = base.path_join("b.md")
	var src : String = base.path_join("src/")
	var asked : Array = []
	panel.file_action_requested.connect(func(action : String, keys : Array[String], target : String) -> void: asked.append([action, keys, target]))
	var closed : Array = []
	panel.files_close_requested.connect(func(paths : Array[String]) -> void: closed.append(paths))

	# right-click an unselected row: selects just it, the menu opens
	tree.select(b)
	tree._on_row_gui_input(_click(MOUSE_BUTTON_RIGHT), tree._rows[a])
	_expect(tree.selected() == [a] and panel._menu.visible, "right-click an unselected row: selects it, menu shown")
	_expect(panel._menu.item_count >= 8, "menu has the items: %d" % panel._menu.item_count)
	_expect(panel._menu.is_item_disabled(panel._menu.get_item_index(FolderPanel.MenuItem.PASTE)), "nothing copied: Paste greyed")
	panel._menu.hide()
	# right-click a selected row keeps the whole selection
	tree._on_row_gui_input(_click(MOUSE_BUTTON_LEFT, true), tree._rows[b])
	tree._on_row_gui_input(_click(MOUSE_BUTTON_RIGHT), tree._rows[b])
	_expect(tree.selected() == [a, b], "right-click a selected row: selection kept: %s" % [tree.selected()])
	panel._menu.hide()

	# cut dims, paste on a folder asks to move into it, clipboard empties
	panel._on_menu_id_pressed(FolderPanel.MenuItem.CUT)
	_expect(_style(tree, a) == &"DimLabel" and _style(tree, b) == &"DimLabel", "cut rows dimmed")
	tree._on_row_gui_input(_click(MOUSE_BUTTON_RIGHT), tree._rows[src])
	panel._menu.hide()
	panel._on_menu_id_pressed(FolderPanel.MenuItem.PASTE)
	_expect(asked.back() == ["move", [a, b], base.path_join("src")], "paste after cut: move into the folder: %s" % [asked.back()])
	_expect(panel._clipboard.is_empty() and _style(tree, b) != &"DimLabel", "after a cut's paste: clipboard empty, undimmed")

	# copy, paste on a file goes into its folder; the clipboard stays
	tree.select(b)
	panel._on_menu_id_pressed(FolderPanel.MenuItem.COPY)
	tree._on_row_gui_input(_click(MOUSE_BUTTON_RIGHT), tree._rows[a])
	panel._menu.hide()
	panel._on_menu_id_pressed(FolderPanel.MenuItem.PASTE)
	_expect(asked.back() == ["copy", [b], base], "paste after copy on a file: into its folder: %s" % [asked.back()])
	_expect(panel._clipboard == [b], "copy: clipboard kept for another paste")

	for item : Array in [[FolderPanel.MenuItem.DUPLICATE, "duplicate"], [FolderPanel.MenuItem.RENAME, "rename"], [FolderPanel.MenuItem.SET_EXTENSION, "set_extension"], [FolderPanel.MenuItem.DELETE, "delete"]]:
		panel._on_menu_id_pressed(item[0])
		_expect(asked.back() == [item[1], [a], ""], "%s asked: %s" % [item[1], asked.back()])
	panel._on_menu_id_pressed(FolderPanel.MenuItem.CLOSE)
	_expect(closed.back() == [a], "Close: the open files: %s" % [closed])

	# keys, while the tree has focus; they follow the menu's greying
	var copy_keys : String = panel._menu.get_item_shortcut(panel._menu.get_item_index(FolderPanel.MenuItem.COPY)).get_as_text()
	_expect(copy_keys.contains("C"), "the menu shows Copy's keys: %s" % copy_keys)
	tree.grab_focus()
	tree.select(b)
	_press(KEY_C, true)
	_expect(panel._clipboard == [b] and not panel._clipboard_cut, "Ctrl+C copies the selection")
	tree.select(a)
	_press(KEY_V, true)
	_expect(asked.back() == ["copy", [b], base], "Ctrl+V: into the selected file's folder: %s" % [asked.back()])
	tree.select(src)
	_press(KEY_V, true)
	_expect(asked.back() == ["copy", [b], base.path_join("src")], "Ctrl+V: into the selected folder: %s" % [asked.back()])
	tree.select(a)
	_press(KEY_D, true)
	_expect(asked.back() == ["duplicate", [a], ""], "Ctrl+D duplicates: %s" % [asked.back()])
	_press(KEY_F2)
	_expect(asked.back() == ["rename", [a], ""], "F2 renames: %s" % [asked.back()])
	_press(KEY_DELETE)
	_expect(asked.back() == ["delete", [a], ""], "Delete deletes (the editor asks): %s" % [asked.back()])
	_press(KEY_X, true)
	_expect(panel._clipboard == [a] and panel._clipboard_cut, "Ctrl+X cuts")
	var count : int = asked.size()
	_press(KEY_C, true, true)
	_expect(panel._clipboard_cut, "Ctrl+Shift+C is not Copy")
	tree.select(base + "/")
	_press(KEY_DELETE)
	_press(KEY_F2)
	_expect(asked.size() == count, "the root: Delete, F2 do nothing")
	# the keys belong to the code while it has focus
	var code : TextEdit = TextEdit.new()
	root.add_child(code)
	code.grab_focus()
	tree.select(b)
	_press(KEY_C, true)
	_expect(panel._clipboard == [a], "Ctrl+C in the code doesn't copy files")
	code.queue_free()

	panel.queue_free()
	_remove_tree(base)


func _check_open_files_tree() -> void:
	var files : OpenFilesTree = OpenFilesTree.new()
	files.custom_minimum_size = Vector2(300, 400)
	root.add_child(files)
	var paths : Array[String] = ["/x/a.md", "/x/y/b.md", "/x/y/c.md"]
	files.set_paths(paths)
	await process_frame
	var tree : AnimatedTree = files._tree
	var closed : Array = []
	files.files_close_requested.connect(func(close : Array[String]) -> void: closed.append(close))
	tree._on_row_gui_input(_click(MOUSE_BUTTON_RIGHT), tree._rows["/x/y/"])
	_expect(files._menu.visible and files._menu.item_count == 1, "open-files tree: a menu with Close only")
	files._menu.hide()
	files._on_menu_id_pressed(0)
	_expect(closed.back() == ["/x/y/b.md", "/x/y/c.md"], "Close on a folder: its files: %s" % [closed])
	files.queue_free()


func _press(key : Key, ctrl : bool = false, shift : bool = false) -> void:
	var event : InputEventKey = InputEventKey.new()
	event.keycode = key
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = true
	root.push_input(event)


func _style(tree : AnimatedTree, key : String) -> StringName:
	return tree._rows[key]._name.theme_type_variation


func _click(button : MouseButton, ctrl : bool = false) -> InputEventMouseButton:
	var click : InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = button
	click.pressed = true
	click.ctrl_pressed = ctrl
	return click


func _remove_tree(path : String) -> void:
	var access : DirAccess = DirAccess.open(path)
	if access == null:
		return
	access.include_hidden = true
	for name : String in access.get_directories():
		_remove_tree(path.path_join(name))
	for name : String in access.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
