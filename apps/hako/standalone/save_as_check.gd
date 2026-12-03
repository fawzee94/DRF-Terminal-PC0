extends SceneTree

# godot --headless --path . --script res://standalone/save_as_check.gd
# Right-click on Save: a menu with Save and Save as…, each showing its
# keys; picking one asks for it. Ctrl+Shift+S is Save as, not also Save.

var failures : int = 0


func _initialize() -> void:
	var sidebar : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	root.add_child(sidebar)
	await process_frame
	var asked : Array[String] = []
	sidebar.save_requested.connect(func() -> void: asked.append("save"))
	sidebar.save_as_requested.connect(func() -> void: asked.append("save_as"))

	var right_click : InputEventMouseButton = InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	sidebar.save_button.gui_input.emit(right_click)
	var menu : PopupMenu = sidebar._save_menu
	_expect(menu.visible and menu.item_count == 3, "right click: the save menu, 3 items")
	_expect(menu.get_item_text(1).begins_with("Save as"), "second item is Save as: %s" % menu.get_item_text(1))
	var keys : String = menu.get_item_shortcut(1).get_as_text() if menu.get_item_shortcut(1) else ""
	_expect(keys.contains("Shift") and keys.contains("S"), "Save as shows its keys: %s" % keys)
	menu.hide()

	sidebar._on_save_menu_id_pressed(Sidebar.SAVE_ID)
	sidebar._on_save_menu_id_pressed(Sidebar.SAVE_AS_ID)
	_expect(asked == ["save", "save_as"], "menu items ask for save, save as: %s" % [asked])

	_expect(InputMap.has_action("save_as") and KeybindSettings.ACTIONS.has("save_as"), "save_as action, in Keybinds")
	var keys_event : InputEventKey = InputEventKey.new()
	keys_event.keycode = KEY_S
	keys_event.ctrl_pressed = true
	keys_event.shift_pressed = true
	keys_event.pressed = true
	_expect(keys_event.is_action_pressed("save_as", false, true), "Ctrl+Shift+S is Save as")
	_expect(not keys_event.is_action_pressed("save", false, true), "Ctrl+Shift+S is not Save (exact)")
	sidebar.queue_free()

	await _editor_part()
	print("FAILURES: %d" % failures)
	quit()


# Save as in the whole editor: the dialog starts at the file; the new file
# is written and takes the tab; a file open in another tab is replaced
# (asked first when it has edits); the same path saves.
# Builds the editor and opens temp files: back up the user folder first.
func _editor_part() -> void:
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	var manager : DocumentManager = editor.document_manager
	var dir : String = ProjectSettings.globalize_path("user://save_as_check")
	DirAccess.make_dir_recursive_absolute(dir)
	var a : String = dir.path_join("a.txt")
	var b : String = dir.path_join("b.txt")
	var c : String = dir.path_join("c.txt")
	for path : String in [a, b, c]:
		DirAccess.remove_absolute(path)
	for path : String in [a, b]:
		var file : FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string("old")
		file.close()
		manager.open_file(path)
	manager.switch_to(a)
	await process_frame

	editor._on_save_as_requested()
	var dialogs : Array = editor.get_children().filter(func(node : Node) -> bool: return node is FileDialog)
	_expect(dialogs.size() == 1 and dialogs[0].current_path == a, "Save as: dialog starts at the file: %s" % [dialogs.map(func(d : FileDialog) -> String: return d.current_path)])
	for dialog : FileDialog in dialogs:
		dialog.hide()

	manager.code_edits[a].text = "new"
	editor._save_as_picked(a, a)
	_expect(FileAccess.get_file_as_string(a) == "new" and not manager.is_dirty(a), "the same path just saves")

	manager.code_edits[a].text = "newer"
	editor._save_as_picked(c, a)
	_expect(FileAccess.get_file_as_string(c) == "newer", "the new file is written")
	_expect(manager.active_path == c and not a in manager.code_edits, "the tab is now the new file")
	_expect(FileAccess.get_file_as_string(a) == "new", "the old file is untouched")

	# onto a clean file open in another tab: that tab closes, this one takes it
	var c_edit : CodeEdit = manager.code_edits[c]
	editor._save_as_picked(b, c)
	_expect(FileAccess.get_file_as_string(b) == "newer", "onto an open tab: overwritten")
	_expect(manager.active_path == b and manager.code_edits[b] == c_edit and not c in manager.code_edits, "onto an open tab: one tab, focused: %s" % [manager.code_edits.keys()])

	# onto a tab with unsaved edits: asked first; Cancel keeps everything
	manager.open_file(a)
	manager.code_edits[a].text = "a edits"
	manager.switch_to(b)
	manager.code_edits[b].text = "b text"
	editor._save_as_picked(a, b)
	var asks : Array = _visible_confirms(editor)
	_expect(asks.size() == 1 and asks[0].dialog_text.contains("unsaved"), "onto a tab with edits: asked first")
	_expect(FileAccess.get_file_as_string(a) == "new" and a in manager.code_edits and manager.active_path == b, "asked: nothing changed yet")
	for ask : ConfirmationDialog in asks:
		ask.hide()
	_expect(FileAccess.get_file_as_string(a) == "new" and manager.code_edits[a].text == "a edits", "Cancel: the edits stay")
	editor._save_as_picked(a, b)
	asks = _visible_confirms(editor)
	if asks.size() == 1:
		asks[0].confirmed.emit()
		asks[0].hide()
	_expect(FileAccess.get_file_as_string(a) == "b text" and manager.active_path == a and not b in manager.code_edits, "Overwrite: replaced, focused")

	# Untitled saved onto a file open in another tab: replaced the same way
	manager.open_file(b)
	manager.new_document()
	var untitled : String = manager.active_path
	manager.code_edits[untitled].text = "untitled"
	editor._on_save_requested()
	var untitled_dialogs : Array = editor.get_children().filter(func(node : Node) -> bool: return node is FileDialog and node.visible)
	_expect(untitled_dialogs.size() == 1 and untitled_dialogs[0].current_dir == OS.get_environment("HOME") and untitled_dialogs[0].current_file == untitled, "Untitled: dialog starts at home, its name suggested")
	if untitled_dialogs.size() == 1:
		untitled_dialogs[0].file_selected.emit(b)
		untitled_dialogs[0].hide()
	_expect(FileAccess.get_file_as_string(b) == "untitled" and manager.active_path == b and not untitled in manager.code_edits, "Untitled onto an open tab: replaced, focused")

	for path : String in [a, b, c]:
		manager.close_document(path)
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)


func _visible_confirms(editor : Node) -> Array:
	return editor.get_children().filter(func(node : Node) -> bool: return node is ConfirmationDialog and not node is FileDialog and node.visible)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
