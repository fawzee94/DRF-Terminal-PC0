extends SceneTree

# godot --headless --path . --script res://standalone/outline_sidebar_check.gd
# The outline pane in the sidebar: under the files in a remembered split,
# showing the active document, following a switch, emptying when all are
# closed, adding a row after typing, the toolbar toggle. Writes
# user://session.json and layout.cfg (builds the whole editor): both are
# backed up and put back.

const SESSION_PATH : String = "user://session.json"
const USER_FILES : Array[String] = [SESSION_PATH, SplitMemory.SETTINGS_PATH]

var failures : int = 0


func _initialize() -> void:
	# path → its bytes; a file missing at the start is removed at the end
	var backups : Dictionary[String, PackedByteArray] = {}
	for path : String in USER_FILES:
		if FileAccess.file_exists(path):
			backups[path] = FileAccess.get_file_as_bytes(path)
	# the editor starts from default layout (outline shown, not sorted),
	# whatever the app left there
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SplitMemory.SETTINGS_PATH))
	var dir : String = ProjectSettings.globalize_path("user://outline_sidebar_check")
	DirAccess.make_dir_recursive_absolute(dir)
	var gd : String = dir.path_join("a.gd")
	var md : String = dir.path_join("b.md")
	FileAccess.open(gd, FileAccess.WRITE).store_string("signal hit\nfunc go():\n\tpass\n")
	FileAccess.open(md, FileAccess.WRITE).store_string("# One\n## Two\n")
	var session : Dictionary = {"projects": [{"name": "check", "paths": [gd, md], "active": gd}], "current": 0, "views": {}}
	FileAccess.open(SESSION_PATH, FileAccess.WRITE).store_string(JSON.stringify(session))

	await process_frame
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await create_timer(StandaloneEditor.APP_FADE_SECONDS + 0.2).timeout
	var sidebar : Sidebar = editor.sidebar
	if sidebar.collapsed:
		sidebar.collapse_button.pressed.emit()
		await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS + 0.1).timeout
	var pane : OutlinePane = sidebar.outline_pane
	pane.sorted = false

	var split : SplitMemory = sidebar.nav_panel.get_parent()
	_expect(split.get_parent() == sidebar and split.get_child(1) == sidebar.outline_panel, "main panel and outline panel in one split under the sidebar")
	_expect(sidebar.outline_panel is PanelContainer and pane.get_parent() == sidebar.outline_panel, "outline in its own panel")
	_expect(sidebar.open_files_tree.get_parent() == sidebar.documents_view and sidebar.document_filter.get_parent() == sidebar.documents_view, "files back in the Documents view")
	_expect(sidebar.outline_panel.visible, "outline shown with Documents")
	var swap : float = ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	_expect(not sidebar.outline_panel.visible, "Settings: outline hidden")
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	_expect(sidebar.outline_panel.visible, "back to Documents: outline shown")
	sidebar.set_collapsed(true)
	_expect(not sidebar.outline_panel.visible, "collapsed: outline hidden")
	sidebar.set_collapsed(false)
	_expect(sidebar.outline_panel.visible, "expanded: outline back")
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	sidebar.set_collapsed(true)
	sidebar.set_collapsed(false)
	_expect(not sidebar.outline_panel.visible, "expanded on Settings: outline stays hidden")
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	await _toggle_hides_outline(sidebar, swap)
	for top : bool in [true, false]:
		sidebar.set_toolbar_top(top)
		var index : int = sidebar.tools_panel.get_index()
		_expect(sidebar.tools_panel.get_parent() == sidebar and index == (0 if top else sidebar.get_child_count() - 1), "toolbar %s: outside the split" % ("top" if top else "bottom"))
	_expect(_names(pane) == "hit go", "active a.gd outlined: %s" % _names(pane))

	editor.document_manager.switch_to(md)
	await create_timer(0.3).timeout
	_expect(_names(pane) == "One", "switch to b.md: %s" % _names(pane))
	editor.document_manager.switch_to(gd)
	await create_timer(0.3).timeout

	var code_edit : CodeEdit = editor.document_manager.code_edits[gd]
	code_edit.insert_line_at(3, "func new_one():\n\tpass")
	await create_timer(RegionParser.REPARSE_DEBOUNCE_SECONDS + 0.3).timeout
	_expect(_names(pane) == "hit go new_one", "typing adds a row: %s" % _names(pane))

	split.split_offset = 123
	split.drag_ended.emit()
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	_expect(config.get_value("outline", "offset", 0) == 123, "split saved under [outline]")

	editor.document_manager.close_document(md)
	editor.document_manager.close_document(gd)
	await process_frame
	_expect(pane.empty_label.visible, "all closed: empty")

	for file : String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	editor.free()
	for path : String in USER_FILES:
		if backups.has(path):
			FileAccess.open(path, FileAccess.WRITE).store_buffer(backups[path])
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("FAILURES: %d" % failures)
	quit()


# the toolbar toggle: contents fade, then the panel shrinks while the main
# one grows (and back); stays hidden through a view swap and a collapse;
# saved; the divider only borrowed
func _toggle_hides_outline(sidebar : Sidebar, swap : float) -> void:
	var fade : float = ViewSwap.OUT_SECONDS + Sidebar.OUTLINE_SHRINK_SECONDS + ViewSwap.IN_SECONDS + 0.1
	var split : SplitContainer = sidebar.panels
	# room for the outline to shrink and grow (the headless window is tiny)
	sidebar.custom_minimum_size.y = 700
	await process_frame
	await process_frame
	var offset : int = split.split_offset
	var nav_height : float = sidebar.nav_panel.size.y
	sidebar.outline_button.toggled.emit(false)
	await create_timer(ViewSwap.OUT_SECONDS + Sidebar.OUTLINE_SHRINK_SECONDS / 2.0).timeout
	var growing : float = sidebar.nav_panel.size.y
	_expect(sidebar.outline_panel.visible and growing > nav_height + 10.0 and growing < split.size.y - 20.0, "toggle off: the main panel grows (%d → %d of %d)" % [nav_height, growing, split.size.y])
	await create_timer(fade).timeout
	_expect(not sidebar.outline_panel.visible and not sidebar.outline_button.button_pressed, "toggle off: outline hidden")
	_expect(split.split_offset == offset and not split.has_theme_constant_override("separation"), "toggle off: divider and gap put back (%d, was %d)" % [split.split_offset, offset])
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	_expect(config.get_value("outline", "visible", true) == false, "toggle saved under [outline] visible")
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	_expect(not sidebar.outline_panel.visible, "toggled off: back to Documents keeps it hidden")
	sidebar.set_collapsed(true)
	sidebar.show_panels_for_slide()
	_expect(not sidebar.outline_panel.visible, "toggled off: the slide doesn't show it")
	sidebar.set_collapsed(false)
	_expect(not sidebar.outline_panel.visible, "toggled off: expanded keeps it hidden")
	sidebar.outline_button.toggled.emit(true)
	await create_timer(Sidebar.OUTLINE_SHRINK_SECONDS / 2.0).timeout
	var shrinking : float = sidebar.nav_panel.size.y
	_expect(not sidebar.outline_pane.visible and shrinking < split.size.y - 20.0 and shrinking > nav_height + 10.0, "toggle on: the empty panel grows back (main %d)" % shrinking)
	await create_timer(fade).timeout
	_expect(sidebar.outline_panel.visible and sidebar.outline_pane.modulate.a == 1.0, "toggle on: outline back, opaque")
	_expect(split.split_offset == offset and absf(sidebar.nav_panel.size.y - nav_height) < 1.0, "toggle on: at the saved divider (%d, main %d was %d)" % [split.split_offset, sidebar.nav_panel.size.y, nav_height])
	# a view swap mid fade: the fade stops at its end, the swap takes over
	sidebar.outline_button.toggled.emit(false)
	await create_timer(0.05).timeout
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	sidebar.settings_button.pressed.emit()
	await create_timer(swap).timeout
	_expect(not sidebar.outline_panel.visible, "hidden mid fade, then a view swap: stays hidden")
	sidebar.outline_button.toggled.emit(true)
	await create_timer(0.05).timeout
	sidebar.set_collapsed(true)
	sidebar.set_collapsed(false)
	_expect(sidebar.outline_panel.visible and sidebar.outline_pane.visible and sidebar.outline_pane.modulate.a == 1.0, "shown mid fade, then collapse / expand: shown, opaque")
	_expect(split.split_offset == offset, "shown mid fade, then collapse / expand: divider put back")
	sidebar.custom_minimum_size.y = 0


func _names(pane : OutlinePane) -> String:
	var names : PackedStringArray = []
	for key : String in pane.tree.children_of(""):
		names.append(pane.tree._rows[key]._label)
	return " ".join(names)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
