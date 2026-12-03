extends SceneTree

# godot --headless --path . --script res://standalone/folder_sidebar_check.gd
# The sidebar with a folder project: FolderPanel in place of the open
# files tree (and back for an ordinary one), a click asks to open the
# file, folder toggles are reported as the project's open folders, the
# New project menu, and the Open view's choose-a-folder mode.
# Loads sidebar.tscn only: no session or editor. Temp folder deleted.

var failures : int = 0


const LAYOUT : String = "user://layout.cfg"


func _initialize() -> void:
	var layout_backup : PackedByteArray = FileAccess.get_file_as_bytes(LAYOUT)
	var base : String = OS.get_cache_dir().path_join("folder_sidebar_check_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base.path_join("sub"))
	FileAccess.open(base.path_join("a.gd"), FileAccess.WRITE).store_string("x\n")
	var sidebar : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	sidebar.size = Vector2(320, 800)
	root.add_child(sidebar)
	await process_frame
	await process_frame
	var events : Array = []
	sidebar.file_open_requested.connect(func(path : String) -> void: events.append(["open", path]))
	sidebar.project_option_changed.connect(func(index : int, key : String, value : Variant) -> void: events.append([index, key, value]))
	sidebar.folder_project_requested.connect(func(path : String) -> void: events.append(["folder", path]))
	sidebar.new_project_requested.connect(func() -> void: events.append(["new"]))

	var folder : Dictionary = {"name": "game", "paths": [], "active": "", "root": base, "show_hidden": false, "hide_extensions": true, "hidden_extensions": [], "open_folders": []}
	sidebar.show_projects([{"name": "ONE", "paths": [], "active": ""}, folder], 1)
	await process_frame
	_expect(sidebar.folder_panel.visible and not sidebar.open_files_tree.visible, "folder project: FolderPanel shown")
	var tree : AnimatedTree = sidebar.folder_panel._tree
	_expect(tree.has_row(base.path_join("a.gd")), "folder listed")

	tree._on_row_gui_input(_left(), tree._rows[base.path_join("a.gd")])
	_expect(events == [["open", base.path_join("a.gd")]], "click asks to open %s" % [events])
	events.clear()
	tree.set_open(base.path_join("sub") + "/", true, false)
	_expect(events == [[1, "open_folders", [base + "/", base.path_join("sub") + "/"]]], "open folders reported for the project %s" % [events])

	# the filter bar searches the whole folder; Enter opens the first match
	events.clear()
	sidebar.document_filter.text = "a.g"
	sidebar.document_filter.text_changed.emit("a.g")
	await create_timer(FileSearch.DEBOUNCE_SECONDS + 0.4).timeout
	_expect(sidebar.folder_panel.first_result() == base.path_join("a.gd"), "filter finds a.gd")
	sidebar.document_filter.text_submitted.emit("a.g")
	_expect(events == [["open", base.path_join("a.gd")]], "Enter opens the first match %s" % [events])
	sidebar.document_filter.clear()
	sidebar._refresh_now()
	_expect(sidebar.folder_panel._tree.visible, "cleared filter: tree back")

	sidebar.show_projects([{"name": "ONE", "paths": [], "active": ""}, folder], 0)
	await process_frame
	_expect(not sidebar.folder_panel.visible and sidebar.open_files_tree.visible, "ordinary project: open files tree back")

	# ordinary project: opening a file slides its row; the filter and a
	# project switch don't
	var one : Array = [{"name": "ONE", "paths": ["/p/a.txt"], "active": ""}, folder]
	sidebar.add_document("/p/a.txt")
	sidebar.show_projects(one, 0)
	await process_frame
	await create_timer(Reveal.SECONDS + 0.05).timeout
	var inner : AnimatedTree = sidebar.open_files_tree._tree
	one[0].paths = ["/p/a.txt", "/p/b.txt"]
	sidebar.add_document("/p/b.txt")
	sidebar.show_projects(one, 0)
	await process_frame
	_expect(inner.has_row("/p/b.txt") and inner._blocks["/p/b.txt"].is_sliding(), "opened file slides in")
	await create_timer(Reveal.SECONDS + 0.05).timeout
	sidebar.document_filter.text = "a.txt"
	sidebar._refresh_now()
	_expect(not inner.has_row("/p/b.txt") and not _any_sliding(inner), "filter: instant")
	sidebar.document_filter.text = ""
	sidebar._refresh_now()
	_expect(inner.has_row("/p/b.txt") and not _any_sliding(inner), "filter cleared: instant")
	var two : Array = [one[0], {"name": "TWO", "paths": ["/p/c.txt"], "active": ""}]
	sidebar.add_document("/p/c.txt")
	sidebar.show_projects(two, 1)
	await process_frame
	_expect(inner.has_row("/p/c.txt") and not _any_sliding(inner), "project switch: instant")

	events.clear()
	sidebar._on_new_project_menu_id_pressed(Sidebar.NEW_PROJECT_ID)
	_expect(events == [["new"]], "menu: New project")
	events.clear()
	sidebar._on_new_project_menu_id_pressed(Sidebar.NEW_FOLDER_PROJECT_ID)
	await create_timer(0.5).timeout
	var picker : FilePicker = sidebar.file_picker
	_expect(sidebar._shown_view == picker and picker.file_explorer.folders_only and not picker.search_bar.visible, "New project+: Open view in folder mode")
	_expect(sidebar.view_title.text.contains("Choose folder"), "title says so: %s" % sidebar.view_title.text)
	picker.file_explorer.folder_activated.emit(base)
	await create_timer(0.5).timeout
	_expect(events == [["folder", base]] and sidebar._shown_view != picker, "picking a folder asks for the project, view closes %s" % [events])
	sidebar._toggle_view(picker)
	await create_timer(0.5).timeout
	_expect(not picker.file_explorer.folders_only and picker.search_bar.visible, "plain Open afterwards: files again")

	# Open view: home first; ~ / toggles the root; Hidden shows dot-names;
	# both remembered
	var home : String = OS.get_environment("HOME")
	_expect(FilePicker.start_dir_for(home, false) == home and FilePicker.start_dir_for(home, true) == "/" and FilePicker.start_dir_for(base.path_join("missing"), false) == "/", "start folder: home, / when asked or home missing")
	picker.root_button.button_pressed = false
	picker.hidden_toggle.button_pressed = false
	picker.open("")
	_expect(picker.file_explorer.root_dir == home and picker.root_button.text == "~", "opens at home")
	picker.root_button.button_pressed = true
	_expect(picker.file_explorer.root_dir == "/" and picker.root_button.text == "/", "toggle: the whole disk")
	picker.root_button.button_pressed = false
	_expect(picker.file_explorer.root_dir == home, "toggle again: home")
	picker.hidden_toggle.button_pressed = true
	_expect(picker.file_explorer.show_hidden, "Hidden tick shows dot-names")
	_expect(picker.hidden_toggle.text == "Hidden" and picker.hidden_toggle.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "Hidden tick keeps its label")
	picker.root_button.button_pressed = true
	var again : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_expect(again.file_picker.root_button.button_pressed and again.file_picker.hidden_toggle.button_pressed, "both remembered")
	again.file_picker.open("", true)
	again.file_picker.root_button.button_pressed = false
	_expect(again.file_picker.file_explorer.folders_only and again.file_picker.file_explorer.root_dir == home, "folder mode survives the toggle")
	again.queue_free()

	sidebar.queue_free()
	for path : String in [base.path_join("a.gd"), base.path_join("sub"), base]:
		DirAccess.remove_absolute(path)
	if layout_backup.is_empty():
		DirAccess.remove_absolute(LAYOUT)
	else:
		FileAccess.open(LAYOUT, FileAccess.WRITE).store_buffer(layout_backup)
	print("FAILURES: %d" % failures)
	quit()


func _any_sliding(tree : AnimatedTree) -> bool:
	return tree._blocks.values().any(func(block : Reveal) -> bool: return block.is_sliding())


func _left() -> InputEventMouseButton:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)
