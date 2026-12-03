extends SceneTree

# godot --headless --path . --script res://standalone/templates_check.gd
# Templates: plain files in a folder (here a temp one, removed after):
# names sorted, hidden files skipped, saved and read back, bad names.
# A new document from text: Untitled with the template's extension,
# highlighted, the text in, no undo, unsaved. Save as template from the
# Save menu: named (file name in), an existing name asks to replace.
# New button right-click: templates, a new document from one, delete
# (asked), the folder; none yet greys the rows.
# Writes user://session.json: back up the user folder first.

var failures : int = 0


func _initialize() -> void:
	var dir : String = ProjectSettings.globalize_path("user://templates_check")
	_expect(Templates.names(dir).is_empty(), "no folder yet: no templates")
	_expect(Templates.save(dir, "b note.md", "# B") == OK and Templates.save(dir, "a.gd", "# A") == OK and Templates.save(dir, "Z", "z") == OK, "saved (folder made)")
	FileAccess.open(dir.path_join(".hidden"), FileAccess.WRITE).store_string("h")
	_expect(Templates.names(dir) == ["a.gd", "b note.md", "Z"], "names sorted, hidden skipped: %s" % [Templates.names(dir)])
	_expect(Templates.text_of(dir, "b note.md") == "# B" and Templates.exists(dir, "a.gd") and not Templates.exists(dir, "c"), "read back, exists")
	_expect(Templates.name_problem("") != "" and Templates.name_problem("a/b") != "" and Templates.name_problem(".x") != "" and Templates.name_problem("ok.md") == "", "name problems")
	for name : String in Templates.names(dir) + [".hidden"]:
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)

	var area : MarginContainer = MarginContainer.new()
	root.add_child(area)
	var manager : DocumentManager = DocumentManager.new(area)
	manager.new_document()
	_expect(manager.active_path.begins_with("Untitled-") and manager.active_path.get_extension().is_empty(), "plain new document: Untitled-N")
	manager.new_document("# from a template\n", "gd")
	var id : String = manager.active_path
	var code_edit : CodeEdit = manager.code_edits[id]
	_expect(id.begins_with("Untitled-") and id.ends_with(".gd") and not id.is_absolute_path(), "from a template: Untitled-N.gd: %s" % id)
	_expect(code_edit.text == "# from a template\n" and not code_edit.has_undo(), "text in, no undo")
	_expect(code_edit.has_comment_delimiter("#"), "GDScript highlighting")
	_expect(manager.is_dirty(id) and id in manager.dirty_paths(), "unsaved, reported")
	for path : String in manager.code_edits.keys():
		manager.close_document(path)
	area.queue_free()
	await _editor_part()
	print("FAILURES: %d" % failures)
	quit()


# Save as template from the Save menu, in the whole editor, on a temp
# templates folder. Builds the editor and opens a temp file.
func _editor_part() -> void:
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	var dir : String = ProjectSettings.globalize_path("user://templates_check_editor")
	editor.templates_dir = dir
	var manager : DocumentManager = editor.document_manager
	var report : String = ProjectSettings.globalize_path("user://templates_check_report.md")
	FileAccess.open(report, FileAccess.WRITE).store_string("R")
	manager.open_file(report)
	var sidebar : Sidebar = editor.sidebar
	var menu : PopupMenu = sidebar._save_menu
	_expect(menu.get_item_text(menu.get_item_index(Sidebar.SAVE_AS_TEMPLATE_ID)).begins_with("Save as template"), "Save menu: Save as template")

	sidebar._on_save_menu_id_pressed(Sidebar.SAVE_AS_TEMPLATE_ID)
	var ask : ConfirmationDialog = _dialog(editor)
	var field : LineEdit = _field(ask)
	_expect(field.text == "templates_check_report.md" and field.get_selected_text() == "templates_check_report", "name dialog: file name in, stem selected")
	field.text = "rep.md"
	field.text_submitted.emit(field.text)
	_expect(Templates.text_of(dir, "rep.md") == "R", "saved as a template")

	# the same name again: asked first; Cancel keeps the old one
	manager.code_edits[report].text = "R2"
	sidebar._on_save_menu_id_pressed(Sidebar.SAVE_AS_TEMPLATE_ID)
	field = _field(_dialog(editor))
	field.text = "rep.md"
	field.text_submitted.emit(field.text)
	var replace : ConfirmationDialog = _dialog(editor)
	_expect(replace.dialog_text.contains("rep.md") and replace.dialog_text.contains("Replace"), "existing name: asked: %s" % replace.dialog_text)
	replace.canceled.emit()
	replace.hide()
	_expect(Templates.text_of(dir, "rep.md") == "R", "Cancel: the old template stays")
	sidebar._on_save_menu_id_pressed(Sidebar.SAVE_AS_TEMPLATE_ID)
	field = _field(_dialog(editor))
	field.text = "rep.md"
	field.text_submitted.emit(field.text)
	replace = _dialog(editor)
	replace.confirmed.emit()
	replace.hide()
	_expect(Templates.text_of(dir, "rep.md") == "R2", "Replace: the new text")

	# Untitled: an empty name, greyed until typed
	manager.new_document()
	sidebar._on_save_menu_id_pressed(Sidebar.SAVE_AS_TEMPLATE_ID)
	ask = _dialog(editor)
	_expect(_field(ask).text.is_empty() and ask.get_ok_button().disabled, "Untitled: empty name, greyed")
	ask.hide()

	await _new_menu_part(editor, dir)

	for path : String in manager.code_edits.keys():
		manager.close_document(path)
	DirAccess.remove_absolute(report)
	for name : String in Templates.names(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)


# The New button's right-click menu: templates in order, a new document
# from one, delete (asked), the folder; an empty folder greys the rows.
func _new_menu_part(editor : StandaloneEditor, dir : String) -> void:
	var sidebar : Sidebar = editor.sidebar
	var manager : DocumentManager = editor.document_manager
	editor.trash = func(path : String) -> Error: return DirAccess.remove_absolute(path)
	Templates.save(dir, "b.gd", "# b\n")
	var right_click : InputEventMouseButton = InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	sidebar.new_button.gui_input.emit(right_click)
	var menu : PopupMenu = sidebar._new_menu
	var texts : Array[String] = []
	for index : int in menu.item_count:
		texts.append(menu.get_item_text(index))
	_expect(menu.visible and texts.slice(0, 5) == ["New document", "", "b.gd", "rep.md", ""], "New menu: New document, then the templates: %s" % [texts])
	_expect("Open templates folder" in texts and texts.any(func(text : String) -> bool: return text.begins_with("Delete template")), "New menu: delete submenu, open folder")
	_expect(menu.get_item_shortcut(0) != null, "New document shows its keys")
	menu.hide()

	sidebar._on_new_menu_id_pressed(menu.get_item_id(texts.find("b.gd")))
	var id : String = manager.active_path
	_expect(id.ends_with(".gd") and manager.code_edits[id].text == "# b\n", "a template: a new Untitled-N.gd with its text: %s" % id)

	var delete_menu : PopupMenu = sidebar._delete_template_menu
	sidebar._on_delete_template_id_pressed(delete_menu.get_item_id(1))
	var ask : ConfirmationDialog = _dialog(editor)
	_expect(ask.dialog_text.contains("rep.md"), "delete: asked: %s" % ask.dialog_text)
	ask.canceled.emit()
	ask.hide()
	_expect(Templates.exists(dir, "rep.md"), "Cancel: kept")
	sidebar._on_delete_template_id_pressed(delete_menu.get_item_id(1))
	ask = _dialog(editor)
	ask.confirmed.emit()
	ask.hide()
	_expect(not Templates.exists(dir, "rep.md") and Templates.exists(dir, "b.gd"), "delete: only that one gone")

	# the folder request (the editor's file-manager handler is unplugged)
	sidebar.templates_folder_requested.disconnect(editor._open_templates_folder)
	var asked : Array[bool] = []
	sidebar.templates_folder_requested.connect(func() -> void: asked.append(true))
	sidebar._on_new_menu_id_pressed(Sidebar.OPEN_TEMPLATES_ID)
	_expect(asked.size() == 1, "Open templates folder: asked")

	DirAccess.remove_absolute(dir.path_join("b.gd"))
	sidebar.new_button.gui_input.emit(right_click)
	var empty : int = -1
	for index : int in menu.item_count:
		if menu.get_item_text(index) == "No templates yet":
			empty = index
	var delete_row : int = menu.get_item_index(Sidebar.DELETE_TEMPLATE_ID)
	_expect(empty != -1 and menu.is_item_disabled(empty) and menu.is_item_disabled(delete_row), "no templates: a greyed row, delete greyed")
	menu.hide()


func _dialog(editor : Node) -> ConfirmationDialog:
	var open : Array = editor.get_children().filter(func(node : Node) -> bool: return node is ConfirmationDialog and node.visible)
	return open.back() if not open.is_empty() else ConfirmationDialog.new()


func _field(dialog : ConfirmationDialog) -> LineEdit:
	var fields : Array = dialog.find_children("*", "LineEdit", true, false)
	return fields[0] if not fields.is_empty() else LineEdit.new()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
