extends SceneTree

# guard.sh godot --headless --path . --script res://standalone/sidebar_collapse_check.gd
# Builds the whole editor: it restores the session and writes layout.cfg
# and general.cfg; all three are backed up and put back, and it starts
# from a default layout and general settings. Collapse and expand slide: the
# editor's edge glides and the panel fades, reversible mid-way, and settle
# into the same layout as before.

const USER_FILES : Array[String] = ["user://session.json", SplitMemory.SETTINGS_PATH, GeneralSettings.SETTINGS_PATH]

var failures : int = 0


func _initialize() -> void:
	# path → its bytes; a file missing at the start is removed at the end
	var backups : Dictionary[String, PackedByteArray] = {}
	for path : String in USER_FILES:
		if FileAccess.file_exists(path):
			backups[path] = FileAccess.get_file_as_bytes(path)
	# defaults, whatever the app left there (a saved sidebar width, the
	# sidebar on the right…)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SplitMemory.SETTINGS_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GeneralSettings.SETTINGS_PATH))
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	# the headless window is tiny, give the editor a real one
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1200, 800)
	await _frames()
	# the app fades in at startup: the scroll fades take its alpha too
	await create_timer(StandaloneEditor.APP_FADE_SECONDS + 0.1).timeout
	var layout : SplitMemory = editor.layout
	var margin : Control = editor.sidebar_margin
	var sidebar : Sidebar = editor.sidebar
	var editor_margin : Control = layout.get_node("EditorMargin")
	# the saved layout may start collapsed: expand and let the slide end
	if sidebar.collapsed:
		sidebar.collapse_button.pressed.emit()
		await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS + 0.1).timeout
	# these checks are for the sidebar on the left
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = false
	sidebar.general_panel._toggles["toolbar_top"].button_pressed = false
	# narrow on purpose: a view wider than the split breaks "width back"
	layout.split_offset = 210
	await _frames()
	var width : float = margin.size.x

	var expanded_left : float = editor_margin.global_position.x
	sidebar.collapse_button.pressed.emit()
	await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS / 2.0).timeout
	var mid_left : float = editor_margin.global_position.x + editor_margin.get_theme_constant("margin_left")
	var mid_alpha : float = sidebar.nav_panel.modulate.a
	var mid_bottom : int = editor_margin.get_theme_constant("margin_bottom")
	_expect(mid_bottom > StandaloneEditor.SIDE_GAP and mid_bottom < editor._collapsed_bar_height(), "halfway the code moves up: %d" % mid_bottom)
	_expect(mid_left < expanded_left and mid_left > layout.global_position.x + StandaloneEditor.SIDE_GAP, "halfway the editor edge glides: %.0f (from %.0f)" % [mid_left, expanded_left])
	_expect(mid_alpha > 0.0 and mid_alpha < 1.0 and sidebar.nav_panel.visible, "halfway the panel fades: %.2f" % mid_alpha)
	var mid_corner : int = (sidebar.tools_panel.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_left
	_expect(mid_corner > 0 and mid_corner < 16, "halfway the toolbar's top corners round: %d" % mid_corner)
	var fades : Array = sidebar.nav_panel.find_children("*", "EdgeFade", true, false)
	_expect(not fades.is_empty() and fades.all(func(fade : EdgeFade) -> bool: return absf(fade.modulate.a - sidebar.nav_panel.modulate.a) < 0.05), "halfway the scroll fades fade with the panel: %s vs %.2f" % [fades.map(func(fade : EdgeFade) -> float: return fade.modulate.a), sidebar.nav_panel.modulate.a])
	await _settle()
	_expect(sidebar.collapsed and not sidebar.nav_panel.visible, "button collapses")
	_expect(is_equal_approx(sidebar.nav_panel.modulate.a, 1.0), "panel alpha back to 1 at rest")
	_expect(not sidebar.tools_panel.has_theme_stylebox_override("panel"), "toolbar back on the theme's style at rest")
	_expect(absf(editor_margin.size.x - layout.size.x) < 1.0, "editor %.0f wide, layout %.0f" % [editor_margin.size.x, layout.size.x])
	_expect(absf(margin.size.x - width) < 1.0, "toolbar keeps the sidebar width")
	_expect(absf(margin.get_global_rect().end.y - layout.get_global_rect().end.y) < 1.0, "toolbar sits at the bottom")
	_expect(editor_margin.get_global_rect().end.y - editor_margin.get_theme_constant("margin_bottom") <= margin.get_global_rect().position.y + 1.0, "the code ends above the toolbar")
	_expect(editor.get_child(-1) == margin, "toolbar drawn over the editor")
	_expect(margin.z_index > editor.edge_fade.z_index, "toolbar drawn over the edge fade")
	_expect(editor_margin.get_theme_constant("margin_left") > 0, "editor has a left gap")
	_expect(_saved_collapsed() == true, "collapsed saved")

	sidebar.settings_button.pressed.emit()
	await process_frame
	_expect(sidebar._shown_view == sidebar.settings_view and sidebar._view_swap.is_playing(), "Settings: shown at once in the state, the view fades through")
	await _settle()
	_expect(not sidebar.collapsed and sidebar.settings_view.visible, "opening Settings expands")
	_expect(layout.get_child(0) == margin, "sidebar back in the split")
	_expect(absf(margin.size.x - width) < 1.0, "sidebar width back %.0f vs %.0f" % [margin.size.x, width])
	_expect(editor_margin.get_theme_constant("margin_left") == 0, "left gap gone")
	_expect(_saved_collapsed() == false, "expanded saved")

	# collapsed with Settings last shown: its button opens it again, not Documents
	sidebar.collapse_button.pressed.emit()
	await _settle()
	sidebar.settings_button.pressed.emit()
	await _settle()
	_expect(not sidebar.collapsed and sidebar._shown_view == sidebar.settings_view and sidebar.settings_view.visible, "collapsed: Settings button reopens Settings")
	# collapsed on a page: its pin shows it; another pin expands onto its page
	var pages : Array[Control] = sidebar.settings_view.all_pages()
	Pinnable.of(pages[3]).activate()
	await _settle()
	sidebar.collapse_button.pressed.emit()
	await _settle()
	Pinnable.of(pages[3]).activate()
	await _settle()
	_expect(not sidebar.collapsed and sidebar._shown_view == sidebar.settings_view and sidebar.settings_view.page() == pages[3], "collapsed: a pin reopens its page")
	sidebar.collapse_button.pressed.emit()
	await _settle()
	Pinnable.of(pages[0]).activate()
	await _settle()
	_expect(not sidebar.collapsed and sidebar._shown_view == sidebar.settings_view and sidebar.settings_view.page() == pages[0], "collapsed: another pin expands onto its page")
	# collapse / expand button: back to what was last shown
	sidebar.collapse_button.pressed.emit()
	await _settle()
	sidebar.collapse_button.pressed.emit()
	await _settle()
	_expect(sidebar._shown_view == sidebar.settings_view and sidebar.settings_view.page() == pages[0], "expand button keeps the last view")
	sidebar._close_view()
	sidebar._close_view()
	await _settle()

	sidebar._shortcuts()["toggle_sidebar"].call()
	await _settle()
	_expect(sidebar.collapsed, "shortcut collapses")
	sidebar._shortcuts()["toggle_sidebar"].call()
	await _settle()
	_expect(not sidebar.collapsed, "shortcut expands")

	# reversed half way: back where it started, in the split
	sidebar._shortcuts()["toggle_sidebar"].call()
	await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS / 2.0).timeout
	sidebar._shortcuts()["toggle_sidebar"].call()
	await _settle()
	_expect(not sidebar.collapsed and layout.get_child(0) == margin, "reversed: expanded, in the split")
	_expect(absf(editor_margin.global_position.x - expanded_left) < 1.0, "reversed: editor edge back %.0f vs %.0f" % [editor_margin.global_position.x, expanded_left])
	_expect(editor_margin.get_theme_constant("margin_left") == 0, "reversed: no left gap")

	# on the right: the right edge glides
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = true
	await _frames()
	var expanded_right : float = editor_margin.get_global_rect().end.x
	sidebar.collapse_button.pressed.emit()
	await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS / 2.0).timeout
	var mid_right : float = editor_margin.get_global_rect().end.x - editor_margin.get_theme_constant("margin_right")
	_expect(mid_right > expanded_right and mid_right < layout.get_global_rect().end.x - StandaloneEditor.SIDE_GAP, "right: halfway the editor edge glides %.0f (from %.0f)" % [mid_right, expanded_right])
	await _settle()
	_expect(sidebar.collapsed and editor_margin.get_theme_constant("margin_right") == StandaloneEditor.SIDE_GAP, "right: collapsed with the gap")
	sidebar.collapse_button.pressed.emit()
	await _settle()
	_expect(absf(editor_margin.get_global_rect().end.x - expanded_right) < 1.0, "right: editor edge back %.0f vs %.0f" % [editor_margin.get_global_rect().end.x, expanded_right])
	sidebar.general_panel._toggles["sidebar_right"].button_pressed = false
	await _frames()

	# the file name opens / closes the info panel through its Reveal
	var reveal : Reveal = sidebar.file_info_reveal
	var was_open : bool = reveal.is_open
	sidebar.current_file_label.clicked.emit()
	_expect(reveal.is_sliding() and reveal.is_open != was_open, "file name click slides the info panel")
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(reveal.visible == reveal.is_open and reveal.is_open == sidebar.file_info_panel.open, "info panel settled as saved")

	# a saved collapsed sidebar starts collapsed, no slide
	editor._save_collapsed(true)
	var restarted : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(restarted)
	await _frames()
	_expect(restarted.sidebar.collapsed and restarted._slide_tween == null and not restarted.sidebar.nav_panel.visible, "startup: collapsed at once, no slide")

	# freed first, so nothing they save on the way out survives
	editor.free()
	restarted.free()
	for path : String in USER_FILES:
		if backups.has(path):
			FileAccess.open(path, FileAccess.WRITE).store_buffer(backups[path])
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("FAILURES: %d" % failures)
	quit()


func _frames() -> void:
	for i : int in 3:
		await process_frame


func _settle() -> void:
	await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS + 0.1).timeout
	await _frames()


func _saved_collapsed() -> Variant:
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	return config.get_value("sidebar", "collapsed", null)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
