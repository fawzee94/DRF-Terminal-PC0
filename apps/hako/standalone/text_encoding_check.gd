extends SceneTree

# godot --headless --path . --script res://standalone/text_encoding_check.gd
# TextEncoding: what reading a file cost (BOM, characters that came out
# as �), writing keeps the BOM. DocumentManager flags a damaged file on
# open, keeps a BOM on save, clears the flag after a save, checks again
# on reload, carries both along a move, forgets them on close. The
# editor marks the name, adds a panel line, asks before saving in place.
# Temp files
# under user://, removed after; writes user://session.json: back up the
# user folder first.

var failures : int = 0
var dir : String


func _initialize() -> void:
	dir = ProjectSettings.globalize_path("user://text_encoding_check")
	DirAccess.make_dir_recursive_absolute(dir)
	_bytes("latin1.txt", [0x63, 0x61, 0x66, 0xE9, 0x20, 0x6E, 0x61, 0xEF, 0x76, 0x65, 0x0A])
	_bytes("cp1252.txt", [0x93, 0x71, 0x94, 0x20, 0x80, 0x0A])
	_bytes("clean.txt", [0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A])
	_bytes("bom.txt", [0xEF, 0xBB, 0xBF, 0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A])
	_bytes("crlf.txt", [0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A])

	var read : Dictionary = TextEncoding.read(_at("latin1.txt"))
	_expect(read.damaged == 2 and not read.bom, "Latin-1: 2 characters damaged: %s" % [read])
	_expect(TextEncoding.read(_at("cp1252.txt")).damaged == 3, "Windows-1252: 3 damaged")
	read = TextEncoding.read(_at("clean.txt"))
	_expect(read.damaged == 0 and not read.bom and read.text == "café\n", "clean UTF-8: nothing damaged")
	read = TextEncoding.read(_at("bom.txt"))
	_expect(read.damaged == 0 and read.bom and read.text == "café\n", "BOM: noted, not in the text")
	_expect(TextEncoding.read(_at("crlf.txt")).damaged == 0, "CRLF: not damaged")
	_expect(TextEncoding.write(_at("out.txt"), "café\n", true) == OK and _hex("out.txt") == "efbbbf636166c3a90a", "write keeps a BOM: %s" % _hex("out.txt"))
	TextEncoding.write(_at("out.txt"), "x", false)
	_expect(_hex("out.txt") == "78", "write without a BOM")

	await _manager_part()
	await _editor_part()
	for name : String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	print("FAILURES: %d" % failures)
	quit()


func _manager_part() -> void:
	var area : MarginContainer = MarginContainer.new()
	root.add_child(area)
	var manager : DocumentManager = DocumentManager.new(area)
	var events : Array = []
	manager.encoding_changed.connect(func(path : String, damaged : int) -> void: events.append([path, damaged]))

	var latin : String = _at("latin1.txt")
	manager.open_file(latin)
	_expect(manager.damaged_count(latin) == 2 and [latin, 2] in events, "opened Latin-1: flagged, reported: %s" % [events])
	_expect(not manager.is_dirty(latin), "flagged, but not unsaved")
	# reload of a file now clean: flag goes
	_bytes("latin1.txt", [0x6F, 0x6B, 0x0A])
	manager.reload_active()
	_expect(manager.damaged_count(latin) == 0 and [latin, 0] in events, "reload: checked again")
	_bytes("latin1.txt", [0x63, 0x61, 0x66, 0xE9, 0x0A])
	manager.reload_active()
	_expect(manager.damaged_count(latin) == 1, "reload of a damaged one: flagged")
	manager.save_current()
	_expect(manager.damaged_count(latin) == 0 and _hex("latin1.txt") == "636166efbfbd0a", "saved: UTF-8 now, flag gone")

	# a BOM is kept on save, and on save as
	var bom : String = _at("bom.txt")
	manager.open_file(bom)
	manager.save_current()
	_expect(_hex("bom.txt") == "efbbbf636166c3a90a", "save keeps the BOM: %s" % _hex("bom.txt"))
	manager.save_as(_at("bom2.txt"))
	_expect(_hex("bom2.txt") == "efbbbf636166c3a90a", "save as keeps the BOM: %s" % _hex("bom2.txt"))
	# a path that can't be written: the tab stays as it was
	var before : String = manager.active_path
	manager.save_as(_at("no_such_folder/x.txt"))
	_expect(manager.active_path == before and before in manager.code_edits, "unwritable save as: the tab stays")

	# a move carries the flag; close forgets it
	var cp : String = _at("cp1252.txt")
	manager.open_file(cp)
	var moved : String = _at("cp1252_moved.txt")
	DirAccess.rename_absolute(cp, moved)
	manager.move_path(cp, moved)
	_expect(manager.damaged_count(moved) == 3 and manager.damaged_count(cp) == 0, "a move carries the flag")
	manager.close_document(moved)
	_expect(manager.damaged_count(moved) == 0 and not moved in manager._damaged, "close forgets it")
	for path : String in manager.code_edits.keys():
		manager.close_document(path)
	area.queue_free()
	await process_frame


# The editor: a mark on the file name and a line in the info panel; an
# in-place save asks first (Cancel keeps the bytes, also from the close
# prompt, which then keeps the tab); Save as elsewhere doesn't ask.
func _editor_part() -> void:
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	var manager : DocumentManager = editor.document_manager
	var sidebar : Sidebar = editor.sidebar
	_bytes("latin_ed.txt", [0x63, 0x61, 0x66, 0xE9, 0x20, 0xEF, 0x0A])
	var latin : String = _at("latin_ed.txt")
	manager.open_file(latin)
	await _settle()
	var mark : Label = sidebar.current_file_label.warning_label
	_expect(mark.visible and mark.tooltip_text.contains("UTF-8"), "the name has a mark: %s" % mark.tooltip_text)
	var line : Label = sidebar.file_info_panel._warning
	_expect(line.get_parent().visible and line.text.contains("2") and line.get_visible_line_count() > 0, "the panel line counts 2, and shows: %s, %d lines" % [line.text, line.get_visible_line_count()])
	var strip_mark : Label = editor.info_strip._file_label.warning_label
	_expect(strip_mark.visible and strip_mark.tooltip_text == mark.tooltip_text, "the info strip's name has the mark too")
	var name_label : Label = sidebar.current_file_label.name_label
	_expect(mark.position.x - name_label.get_rect().end.x < 16.0, "the mark sits right after the name: name ends %.0f, mark at %.0f" % [name_label.get_rect().end.x, mark.position.x])

	editor._on_save_requested()
	var ask : ConfirmationDialog = _dialog(editor)
	_expect(ask.dialog_text.contains("UTF-8") and ask.ok_button_text == "Save anyway", "Save asks: %s" % ask.dialog_text)
	ask.canceled.emit()
	ask.hide()
	_expect(_hex("latin_ed.txt") == "636166e920ef0a", "Cancel: the bytes stay")
	editor._on_save_requested()
	ask = _dialog(editor)
	ask.confirmed.emit()
	ask.hide()
	await _settle()
	_expect(manager.damaged_count(latin) == 0 and _hex("latin_ed.txt") == "636166efbfbd20efbfbd0a", "Save anyway: written as UTF-8")
	_expect(not mark.visible and not line.get_parent().visible and not strip_mark.visible, "saved: marks and line gone")

	# from the close prompt: Cancel here keeps the tab open
	_bytes("cp_ed.txt", [0x93, 0x71, 0x94, 0x0A])
	var cp : String = _at("cp_ed.txt")
	manager.open_file(cp)
	manager.code_edits[cp].insert_text_at_caret("x")
	await process_frame
	editor._close_document(cp)
	var prompt : ConfirmationDialog = _dialog(editor)
	prompt.confirmed.emit()
	prompt.hide()
	ask = _dialog(editor)
	_expect(ask.ok_button_text == "Save anyway", "close prompt's Save asks too")
	ask.canceled.emit()
	ask.hide()
	_expect(cp in manager.code_edits and _hex("cp_ed.txt") == "9371940a", "Cancel: still open, bytes kept")

	# Save as elsewhere: no question, the original untouched
	var count : int = _visible_dialogs(editor)
	editor._save_as_picked(_at("cp_copy.txt"), cp)
	_expect(_visible_dialogs(editor) == count and FileAccess.file_exists(_at("cp_copy.txt")) and _hex("cp_ed.txt") == "9371940a", "Save as elsewhere: no question, original kept")

	for path : String in manager.code_edits.keys():
		manager.close_document(path)


func _settle() -> void:
	await create_timer(ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1).timeout


func _dialog(editor : Node) -> ConfirmationDialog:
	var open : Array = editor.get_children().filter(func(node : Node) -> bool: return node is ConfirmationDialog and node.visible)
	return open.back() if not open.is_empty() else ConfirmationDialog.new()


func _visible_dialogs(editor : Node) -> int:
	return editor.get_children().filter(func(node : Node) -> bool: return node is AcceptDialog and node.visible).size()


func _bytes(name : String, values : Array) -> void:
	var file : FileAccess = FileAccess.open(_at(name), FileAccess.WRITE)
	file.store_buffer(PackedByteArray(values))
	file.close()


func _hex(name : String) -> String:
	return FileAccess.get_file_as_bytes(_at(name)).hex_encode()


func _at(name : String) -> String:
	return dir.path_join(name)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
