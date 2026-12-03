extends SceneTree

# godot --headless --path . --script res://standalone/animated_tree_check.gd
# AnimatedTree: folders slide open / closed (rows below move gradually),
# reversible mid-way; rows added / removed slide in / out; a closed
# folder takes rows without animating. Selection (Ctrl / Shift), clicks,
# double-click, middle-click and keys. Icons, label styles, reveal
# (opens ancestors, scrolls), drop target, edge fade.

var failures : int = 0
var tree : AnimatedTree


func _initialize() -> void:
	tree = AnimatedTree.new()
	tree.custom_minimum_size = Vector2(300, 400)
	root.add_child(tree)
	var toggled : Array = []
	var opening : Array = []
	tree.folder_toggled.connect(func(path : String, is_open : bool) -> void: toggled.append([path, is_open]))
	tree.folder_opening.connect(func(path : String) -> void: opening.append([path, toggled.size()]))
	tree.add_row("a/", "", "a", true, -1, false)
	tree.add_row("a/x", "a/", "x", false, -1, false)
	tree.add_row("a/y", "a/", "y", false, -1, false)
	tree.add_row("b", "", "b", false, -1, false)
	await process_frame
	await process_frame
	var row_h : float = _h("a/")
	_expect(row_h > 0.0, "rows have a height (%.1f)" % row_h)
	_expect(not tree.is_open("a/") and is_equal_approx(_y("b"), _y("a/") + row_h), "starts closed, b right under a")

	# opening slides: b moves down gradually, not in one jump
	tree.set_open("a/", true)
	await process_frame
	await process_frame
	var mid : float = _y("b")
	_expect(mid > _y("a/") + row_h and mid < _y("a/") + 3.0 * row_h, "b mid-slide at %.1f" % mid)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	await process_frame
	_expect(is_equal_approx(_y("b"), _y("a/") + 3.0 * row_h), "open: b below both children (%.1f)" % _y("b"))
	_expect(toggled == [["a/", true]] and opening == [["a/", 0]], "signals: opening before toggled %s %s" % [opening, toggled])
	_expect(tree.open_folders() == ["a/"], "open folders lists a/")

	# reversing mid-way: start closing, reopen before it ends
	tree.set_open("a/", false)
	await create_timer(0.1).timeout
	tree.set_open("a/", true)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	await process_frame
	_expect(tree.is_open("a/") and is_equal_approx(_y("b"), _y("a/") + 3.0 * row_h), "reversed mid-way ends open")

	# add under an open folder slides in
	tree.add_row("a/z", "a/", "z", false)
	await process_frame
	await process_frame
	_expect(tree.children_of("a/") == ["a/x", "a/y", "a/z"], "added at the end %s" % [tree.children_of("a/")])
	_expect(_y("b") < _y("a/") + 4.0 * row_h - 0.5, "new row slides in (b at %.1f)" % _y("b"))
	await create_timer(Reveal.SECONDS + 0.05).timeout
	await process_frame
	_expect(is_equal_approx(_y("b"), _y("a/") + 4.0 * row_h), "added row settled")
	tree.add_row("a/w", "a/", "w", false, 0, false)
	_expect(tree.children_of("a/") == ["a/w", "a/x", "a/y", "a/z"], "index 0 goes first")

	# under a closed folder: no animation, shown when it opens
	tree.add_row("c/", "", "c", true)
	tree.add_row("c/w", "c/", "w", false)
	_expect(not tree.is_open("c/") and tree.has_row("c/w"), "added under a closed folder")
	tree.set_open("c/", true, false)
	await process_frame
	await process_frame
	_expect(tree.is_open("c/") and _row("c/w").is_visible_in_tree(), "opened at once shows it")

	# remove: row and its children gone; removing mid-slide is safe
	tree.set_open("a/", false)
	await create_timer(0.1).timeout
	tree.remove_row("a/")
	_expect(not tree.has_row("a/") and not tree.has_row("a/x"), "removed with children at once")
	await create_timer(Reveal.SECONDS + 0.05).timeout
	_expect(tree.open_folders() == ["c/"], "open folders forgets removed %s" % [tree.open_folders()])
	tree.clear()
	_expect(not tree.has_row("b") and tree.children_of("") == [], "clear empties it")

	await create_timer(0.1).timeout
	await _check_selection()
	await _check_extras()
	await _check_real_input()
	await _check_speed()
	print("FAILURES: %d" % failures)
	quit()


# a/ open (a/x, a/y), b, c/ closed (c/w)
func _check_selection() -> void:
	tree.add_row("a/", "", "a", true, -1, false)
	tree.add_row("a/x", "a/", "x", false, -1, false)
	tree.add_row("a/y", "a/", "y", false, -1, false)
	tree.add_row("b", "", "b", false, -1, false)
	tree.add_row("c/", "", "c", true, -1, false)
	tree.add_row("c/w", "c/", "w", false, -1, false)
	tree.set_open("a/", true, false)
	await process_frame
	var clicked : Array = []
	var activated : Array = []
	var middle : Array = []
	var changes : Array = [0]
	tree.row_clicked.connect(func(path : String) -> void: clicked.append(path))
	tree.rows_activated.connect(func(paths : Array[String]) -> void: activated.append(paths))
	tree.row_middle_clicked.connect(func(path : String) -> void: middle.append(path))
	tree.selection_changed.connect(func() -> void: changes[0] += 1)

	_click("a/x")
	_expect(tree.selected() == ["a/x"] and clicked == ["a/x"] and changes[0] == 1, "plain click selects + clicked")
	_click("a/y", {"ctrl": true})
	_expect(tree.selected() == ["a/x", "a/y"] and clicked.size() == 1, "ctrl adds, no clicked")
	_click("b", {"shift": true})
	_expect(tree.selected() == ["a/y", "b"], "shift: range from the last clicked row %s" % [tree.selected()])
	_click("a/x", {"ctrl": true})
	_click("a/x", {"ctrl": true})
	_expect(tree.selected() == ["a/y", "b"], "ctrl twice toggles back off")
	_click("a/x", {"double": true})
	_expect(activated == [["a/x"]] and clicked.size() == 1, "double-click activates the file %s" % [activated])
	_click("a/")
	_click("a/", {"double": true})
	await create_timer(Reveal.SECONDS + 0.05).timeout
	_expect(not tree.is_open("a/") and activated.size() == 1 and tree.selected() == ["a/"], "double-click on a folder: one toggle, no activate")
	_click("b", {"button": MOUSE_BUTTON_MIDDLE})
	_expect(middle == ["b"] and tree.selected() == ["a/"], "middle-click reports, keeps selection")

	tree.grab_focus()
	tree.select("a/")
	_key(KEY_DOWN)
	_expect(tree.selected() == ["b"], "down skips a closed folder's rows %s" % [tree.selected()])
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_expect(tree.selected() == ["c/"], "down stops at the last row")
	_key(KEY_UP)
	_expect(tree.selected() == ["b"], "up")
	_key(KEY_ENTER)
	_expect(activated.back() == ["b"], "enter activates the selection")
	tree.select("c/")
	_key(KEY_RIGHT)
	_expect(tree.is_open("c/"), "right opens")
	_key(KEY_RIGHT)
	_expect(tree.selected() == ["c/w"], "right again: first child")
	_key(KEY_RIGHT)
	_expect(tree.selected() == ["c/w"], "right on a file: nothing")
	_key(KEY_LEFT)
	_expect(tree.selected() == ["c/"], "left on a file: parent")
	_key(KEY_LEFT)
	_expect(not tree.is_open("c/"), "left on an open folder closes it")
	await create_timer(Reveal.SECONDS + 0.05).timeout

	tree.set_open("c/", true, false)
	tree.select("c/w")
	var before : int = changes[0]
	tree.remove_row("c/w")
	_expect(tree.selected() == [] and changes[0] == before + 1, "removed row leaves the selection")
	tree.select("c/")
	tree.remove_row("c/")
	_expect(tree.selected() == [], "removing a folder drops its selected row")
	await create_timer(Reveal.SECONDS + 0.05).timeout


func _check_extras() -> void:
	tree.clear()
	tree.add_row("c/", "", "c", true, -1, false)
	tree.add_row("b", "", "b", false, -1, false)
	_expect(TreeRow.column_text("main.gd") == ["GD", true] and TreeRow.column_text("a.tar.gz") == ["GZ", true] and TreeRow.column_text("shader.gdshader") == ["GDS\u2026", true] and TreeRow.column_text("a.jsonc") == ["JSO\u2026", true] and TreeRow.column_text("a.json") == ["JSON", true], "column: capital extension; over 4 letters: 3 and …")
	_expect(TreeRow.column_text("Makefile") == [TreeRow.FILE_GLYPH, false] and TreeRow.column_text(".bashrc") == [TreeRow.FILE_GLYPH, false] and TreeRow.column_text(".env.local") == ["LOC\u2026", true], "column: file glyph without an extension, header rule for dots")
	_expect(TreeRow.shown_name("main.gd") == "main" and TreeRow.shown_name("a.tar.gz") == "a.tar" and TreeRow.shown_name("Makefile") == "Makefile" and TreeRow.shown_name(".bashrc") == ".bashrc" and TreeRow.shown_name(".env.local") == ".env", "names without the extension")
	tree.add_row("m.gd", "", "m.gd", false, -1, false)
	tree.add_row("Makefile", "", "Makefile", false, -1, false)
	await process_frame
	_expect(_row("m.gd")._column.text == "GD" and _row("m.gd")._column.theme_type_variation == &"TreeRowExt" and _row("m.gd")._name.text == "m", "file row: GD m")
	_expect(_row("m.gd")._column.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "column aligned left")
	tree.add_row("s.gdshader", "", "s.gdshader", false, -1, false)
	_expect(_row("s.gdshader").tooltip_text == "s.gdshader" and _row("m.gd").tooltip_text == "", "a cut extension: the full name as tooltip")
	tree.remove_row("s.gdshader", false)
	_expect(_row("Makefile")._column.text == TreeRow.FILE_GLYPH and _row("Makefile")._column.theme_type_variation == &"TreeRowExtDim" and _row("Makefile")._name.text == "Makefile", "no extension: dim file glyph, whole name")
	_expect(_row("c/")._column.text == TreeRow.FOLDER_GLYPH and _row("c/")._column.theme_type_variation == &"TreeRowGlyph" and _row("c/")._name.text == "c", "folder row: glyph in the column")
	_expect(_row("c/")._column.size.x > 0.0 and is_equal_approx(_row("c/")._column.size.x, _row("m.gd")._column.size.x), "columns line up (%.1f / %.1f)" % [_row("c/")._column.size.x, _row("m.gd")._column.size.x])
	var width_before : float = _row("m.gd")._column.custom_minimum_size.x
	var bigger : Theme = Theme.new()
	bigger.set_font_size(&"font_size", &"TreeRowExt", 30)
	tree.theme = bigger
	_expect(_row("m.gd")._column.custom_minimum_size.x > width_before * 2.0, "bigger extension font: the column widens (%.1f → %.1f)" % [width_before, _row("m.gd")._column.custom_minimum_size.x])
	tree.theme = null
	_expect(is_equal_approx(_row("m.gd")._column.custom_minimum_size.x, width_before), "back: the column narrows again")
	tree.set_open("c/", true, false)
	_expect(_row("c/")._column.text == TreeRow.OPEN_FOLDER_GLYPH, "open folder glyph")
	tree.set_open("c/", false, false)
	tree.set_row_label_style("Makefile", &"UnsavedTreeRowLabel")
	_expect(_row("Makefile")._name.theme_type_variation == &"UnsavedTreeRowLabel" and _row("Makefile")._column.theme_type_variation == &"TreeRowExtDim", "label style: name only, column stays")
	tree.set_row_hint("Makefile")
	_expect(_row("Makefile")._column.text == "\uf141" and _row("Makefile")._name.theme_type_variation == &"TreeHintLabel" and _row("Makefile")._name.text == "Makefile", "hint row: ⋯ and small text")
	tree.remove_row("m.gd", false)
	tree.remove_row("Makefile", false)
	tree.set_row_icon("b", "\uf444")
	_expect(_row("b")._icon != null and _row("b")._icon.text == "\uf444" and _row("b")._icon.visible, "icon shown")
	tree.set_row_icon("b", "")
	_expect(not _row("b")._icon.visible, "icon hidden")
	tree.set_row_label_style("b", &"DimLabel")
	_expect(_row("b")._name.theme_type_variation == &"DimLabel", "label style")
	tree.set_row_label_style("b", &"")
	_expect(_row("b")._name.theme_type_variation == &"TreeRowLabel", "label style back")

	# a deep reveal opens every ancestor, selects and scrolls
	tree.add_row("d/", "", "d", true, -1, false)
	tree.add_row("d/e/", "d/", "e", true, -1, false)
	tree.add_row("d/e/f", "d/e/", "f", false, -1, false)
	for i : int in 40:
		tree.add_row("pad%d" % i, "", "pad", false, 0, false)
	await process_frame
	tree.reveal("d/e/f")
	await create_timer(Reveal.SECONDS + 0.1).timeout
	await process_frame
	_expect(tree.is_open("d/") and tree.is_open("d/e/") and tree.selected() == ["d/e/f"], "reveal opens + selects")
	var view : Rect2 = tree.get_global_rect()
	_expect(tree.scroll_vertical > 0 and view.encloses(_row("d/e/f").get_global_rect()), "reveal scrolls into view (%d)" % tree.scroll_vertical)

	# drop target
	var drops : Array = []
	tree.dropped.connect(func(path : String, data : Variant) -> void: drops.append([path, data]))
	_expect(not tree._row_can_drop(Vector2.ZERO, "ok", _row("c/")), "no can_drop handed in: nothing drops")
	tree.can_drop = func(_path : String, data : Variant) -> bool: return data == "ok"
	_expect(tree._row_can_drop(Vector2.ZERO, "ok", _row("c/")) and _row("c/").theme_type_variation == &"TreeRowDropTarget", "drop target outlined")
	_expect(not tree._row_can_drop(Vector2.ZERO, "no", _row("b")) and _row("c/").theme_type_variation == &"TreeRow", "refused data, outline moves off")
	tree._row_can_drop(Vector2.ZERO, "ok", _row("d/e/f"))
	tree.notification(Control.NOTIFICATION_DRAG_END)
	_expect(_row("d/e/f").theme_type_variation == &"TreeRowSelected", "drag end: back to selected look")
	tree._row_drop(Vector2.ZERO, "ok", _row("c/"))
	_expect(drops == [["c/", "ok"]], "dropped signal %s" % [drops])

	EdgeFade.attach(tree)
	await process_frame
	await process_frame


# 300 rows (a page of a big folder) show within 0.2 s, the best of 3
# runs so a busy machine doesn't fail it (~0.19 s measured 2026-11-07,
# accepted by the human partner); 2,000 printed.
func _check_speed() -> void:
	var best : float = INF
	for count : int in [300, 300, 300, 2000]:
		tree.clear()
		await create_timer(Reveal.SECONDS + 0.05).timeout
		tree.add_row("/r/", "", "r", true, -1, false)
		tree.set_open("/r/", true, false)
		var start : int = Time.get_ticks_usec()
		for i : int in count:
			tree.add_row("/r/f%d" % i, "/r/", "file_%d.txt" % i, false, -1, false)
		await process_frame
		var ms : float = (Time.get_ticks_usec() - start) / 1000.0
		print("speed: %d rows shown in %.0f ms" % [count, ms])
		if count == 300:
			best = minf(best, ms)
	_expect(best <= 200.0, "300 rows within 200 ms, best of 3 (%.0f ms)" % best)


# Real events through the viewport: a click gives the tree the keys,
# arrow moves keep the selection in view, a row sliding out takes no clicks.
func _check_real_input() -> void:
	tree.clear()
	tree.custom_minimum_size = Vector2(300, 120)
	tree.size = Vector2(300, 120)
	await create_timer(Reveal.SECONDS + 0.05).timeout
	for i : int in 12:
		tree.add_row("f%d" % i, "", "f%d" % i, false, -1, false)
	await process_frame
	await process_frame
	var clicked : Array = []
	tree.row_clicked.connect(func(path : String) -> void: clicked.append(path))
	tree.release_focus()
	_push_click(_row("f0"))
	await process_frame
	_expect(tree.selected() == ["f0"] and tree.has_focus(), "real click selects and focuses the tree")
	for i : int in 8:
		_push_key(KEY_DOWN)
	await process_frame
	await process_frame
	_expect(tree.selected() == ["f8"], "real Down keys move the selection %s" % [tree.selected()])
	_expect(tree.get_global_rect().encloses(_row("f8").get_global_rect()), "selection kept in view (scroll %d)" % tree.scroll_vertical)
	var gone : Control = _row("f8")
	tree.remove_row("f8")
	clicked.clear()
	_push_click(gone)
	await process_frame
	_expect(clicked.is_empty(), "a row sliding out takes no clicks %s" % [clicked])
	await create_timer(Reveal.SECONDS + 0.05).timeout


func _push_click(row : Control) -> void:
	var at : Vector2 = row.get_global_rect().get_center()
	for pressed : bool in [true, false]:
		var event : InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event)


func _push_key(keycode : Key) -> void:
	for pressed : bool in [true, false]:
		var event : InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		root.push_input(event)


func _click(path : String, options : Dictionary = {}) -> void:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = options.get("button", MOUSE_BUTTON_LEFT)
	event.pressed = true
	event.ctrl_pressed = options.get("ctrl", false)
	event.shift_pressed = options.get("shift", false)
	event.double_click = options.get("double", false)
	_row(path).gui_input.emit(event)


func _key(keycode : Key) -> void:
	var event : InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	tree._gui_input(event)


func _row(path : String) -> Control:
	return tree._rows[path]


func _y(path : String) -> float:
	return _row(path).global_position.y


func _h(path : String) -> float:
	return _row(path).size.y


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
