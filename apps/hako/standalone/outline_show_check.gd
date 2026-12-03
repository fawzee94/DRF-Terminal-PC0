extends SceneTree

# godot --headless --path . --script res://standalone/outline_show_check.gd
# The app started with the outline hidden, then the toggle shows it: the
# split has never laid out the outline, yet the empty panel grows back
# smoothly (the main panel is past halfway at half time, not stuck until
# a jump at the end). Toolbar on top, the main panel's bottom corners
# round / square along the shrink.
# Sidebar scene only; writes user://layout.cfg: backed up and put back.

var failures : int = 0


func _initialize() -> void:
	var path : String = SplitMemory.SETTINGS_PATH
	var backup : PackedByteArray = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	var config : ConfigFile = ConfigFile.new()
	config.set_value("outline", "visible", false)
	config.save(path)

	var sidebar : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	# room for the outline to grow (the headless window is tiny)
	sidebar.custom_minimum_size = Vector2(250, 700)
	root.add_child(sidebar)
	await process_frame
	await process_frame
	_expect(not sidebar.outline_panel.visible, "starts hidden")
	var full : float = sidebar.nav_panel.size.y
	sidebar.set_outline_wanted(true)
	await create_timer(Sidebar.OUTLINE_SHRINK_SECONDS / 2.0).timeout
	var mid : float = sidebar.nav_panel.size.y
	await create_timer(Sidebar.OUTLINE_SHRINK_SECONDS / 2.0 + ViewSwap.IN_SECONDS + 0.1).timeout
	var end : float = sidebar.nav_panel.size.y
	# eased out: past halfway at half time
	_expect(mid < (full + end) / 2.0 and mid > end + 10.0, "main panel past halfway at half time (%d → %d → %d)" % [full, mid, end])

	# toolbar on top, the outline is the bottom box: hiding it rounds the
	# main panel's bottom corners along the shrink, showing it squares them
	sidebar.set_toolbar_top(true)
	await process_frame
	sidebar.set_outline_wanted(false)
	await create_timer(ViewSwap.OUT_SECONDS + Sidebar.OUTLINE_SHRINK_SECONDS / 2.0).timeout
	var radius : int = _bottom_radius(sidebar.nav_panel)
	_expect(radius > 0 and radius < 16, "hiding: main panel's bottom corners rounding (%d)" % radius)
	await create_timer(Sidebar.OUTLINE_SHRINK_SECONDS / 2.0 + 0.1).timeout
	_expect(not sidebar.nav_panel.has_theme_stylebox_override("panel") and _bottom_radius(sidebar.nav_panel) == 16, "hidden: round, the theme's own style")
	sidebar.set_outline_wanted(true)
	await create_timer(Sidebar.OUTLINE_SHRINK_SECONDS / 2.0).timeout
	radius = _bottom_radius(sidebar.nav_panel)
	_expect(radius > 0 and radius < 16, "showing: main panel's bottom corners squaring (%d)" % radius)
	await create_timer(Sidebar.OUTLINE_SHRINK_SECONDS / 2.0 + ViewSwap.IN_SECONDS + 0.1).timeout
	_expect(not sidebar.nav_panel.has_theme_stylebox_override("panel") and _bottom_radius(sidebar.nav_panel) == 0, "shown: square, the theme's own style")

	sidebar.free()
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	else:
		FileAccess.open(path, FileAccess.WRITE).store_buffer(backup)
	print("FAILURES: %d" % failures)
	quit()


func _bottom_radius(box : Control) -> int:
	return (box.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_bottom_left


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + message)
