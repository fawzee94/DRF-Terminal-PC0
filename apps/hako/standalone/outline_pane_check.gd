extends SceneTree

# godot --headless --path . --script res://standalone/outline_pane_check.gd
# OutlinePane: rows follow Outline.rows, typing keeps the same row
# objects, a click jumps (into a fold too), a container's name jumps and
# its arrow folds, A→Z sorts and is saved, the empty state; a file tree
# (option off) still folds on a click. Writes user://layout.cfg: backed
# up and put back.

const LAYOUT : String = "user://layout.cfg"
const TEXT : String = "extends Node\nfunc a():\n\tpass\nsignal hit\n@export var speed := 1\nconst MAX = 3\nclass Inner:\n\tvar x\n\tfunc b():\n\t\tpass"

var failures : int = 0
var pane : OutlinePane
var code_edit : CodeEdit
var parser : RegionParser


func _initialize() -> void:
	var backup : PackedByteArray = FileAccess.get_file_as_bytes(LAYOUT)
	var had_layout : bool = FileAccess.file_exists(LAYOUT)
	var box : VBoxContainer = VBoxContainer.new()
	box.size = Vector2(300, 600)
	root.add_child(box)
	code_edit = CodeEdit.new()
	code_edit.line_folding = true
	code_edit.custom_minimum_size = Vector2(300, 200)
	box.add_child(code_edit)
	parser = RegionParser.new()
	parser.code_edit = code_edit
	box.add_child(parser)
	pane = load("res://standalone/outline_pane.tscn").instantiate()
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pane)
	await process_frame
	code_edit.text = TEXT
	pane.sorted = false
	pane.set_document(code_edit, parser, "gd")
	await _frames(3)

	_shows_items()
	_typing_keeps_rows()
	await _click_jumps()
	await _container_click_jumps()
	await _jump_into_fold()
	await _jump_into_wrapped_fold()
	_same_document_keeps_tree()
	_leaf_to_folder_keeps_others()
	_filter_rows()
	_filter_keeps_rows()
	_filter_widen_keeps_rows()
	await _filter_enter_jumps()
	_escape_clears_only()
	_no_matches_text()
	await _filter_survives_switch()
	await _fallback_folded()
	await _region_rows()
	_hidden_skips_rebuild()
	_sort_toggle()
	_empty_state()
	await _file_tree_unchanged()

	if had_layout:
		var file : FileAccess = FileAccess.open(LAYOUT, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LAYOUT))
	print("outline_pane_check: %s" % ("ok" if failures == 0 else "%d FAILED" % failures))
	quit()


func _shows_items() -> void:
	_expect(_shown() == _expected(), "rows follow Outline.rows: %s" % [_shown()])


func _typing_keeps_rows() -> void:
	var before : Dictionary = pane.tree._rows.duplicate()
	code_edit.insert_line_at(0, "# top")
	pane.refresh()
	var same : bool = before.size() == pane.tree._rows.size()
	for key : String in before:
		same = same and pane.tree._rows.get(key) == before[key]
	_expect(same, "a line above keeps every row object")
	_expect(_shown() == _expected(), "rows still in order after typing")


func _click_jumps() -> void:
	await _click(_key("speed"))
	_expect(code_edit.get_caret_line() == 5 and code_edit.get_caret_column() == 12, "click jumps to speed (5, 12): (%d, %d)" % [code_edit.get_caret_line(), code_edit.get_caret_column()])


func _container_click_jumps() -> void:
	var inner : String = _key("Inner")
	await _click(inner)
	_expect(code_edit.get_caret_line() == 7, "click on Inner's name jumps: %d" % code_edit.get_caret_line())
	_expect(pane.tree.is_open(inner), "Inner still open after a name click")
	code_edit.set_caret_line(0)
	var row : TreeRow = pane.tree._rows[inner]
	await _click(inner, row._arrow.get_global_rect().get_center())
	_expect(not pane.tree.is_open(inner), "a click on the arrow folds Inner")
	_expect(code_edit.get_caret_line() == 0, "the arrow doesn't jump")
	pane.tree.set_open(inner, true, false)


func _jump_into_fold() -> void:
	code_edit.fold_line(7)
	_expect(code_edit.get_visible_line_count_in_range(9, 9) == 0, "b hidden by the fold (setup)")
	await _click(_key("b"))
	_expect(code_edit.get_visible_line_count_in_range(9, 9) == 1, "jump into a fold shows the line")
	_expect(code_edit.get_caret_line() == 9, "caret on b: %d" % code_edit.get_caret_line())


func _jump_into_wrapped_fold() -> void:
	code_edit.text = "class Inner: # " + "long ".repeat(60) + "\n\tvar x\n"
	pane.set_document(code_edit, parser, "gd")
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	await _frames(2)
	code_edit.fold_line(0)
	_expect(code_edit.get_visible_line_count_in_range(1, 1) == 0, "x hidden by a wrapped fold (setup)")
	await _click(_key("x"))
	_expect(code_edit.get_visible_line_count_in_range(1, 1) > 0, "jump into a wrapped header's fold shows the line")
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	code_edit.text = TEXT
	pane.set_document(code_edit, parser, "gd")


# a background tab closing hands the same document again: tree left as it is
func _same_document_keeps_tree() -> void:
	var inner : String = _key("Inner")
	pane.tree.set_open(inner, false, false)
	pane.set_document(code_edit, parser, "gd")
	_expect(pane.tree.has_row(inner) and not pane.tree.is_open(inner), "same document again: Inner stays closed")
	pane.tree.set_open(inner, true, false)


# a row gaining its first child is replaced alone, the others stay
func _leaf_to_folder_keeps_others() -> void:
	code_edit.text = "var top\nclass C:\n\tpass\n"
	pane.set_document(code_edit, null, "gd")
	var top : TreeRow = pane.tree._rows.get(_key("top"))
	code_edit.insert_line_at(2, "\tvar y")
	pane.refresh()
	var c : String = _key("C")
	_expect(pane.tree._rows.get(_key("top")) == top, "other rows kept when C gains a child")
	_expect(pane.tree._rows.has(c) and pane.tree._rows[c].is_folder and pane.tree.children_of(c).size() == 1, "C is now a folder holding y")
	_expect(_shown() == _expected(), "rows in order after C gains a child: %s" % [_shown()])
	code_edit.text = TEXT
	pane.set_document(code_edit, parser, "gd")


func _filter_rows() -> void:
	_type_filter("sp")
	_expect(_shown() == _expected() and _labels() == "speed", "filter sp: %s" % _labels())
	_type_filter("inner")
	_expect(_labels() == "Inner x b", "filter inner keeps its members: %s" % _labels())


func _filter_keeps_rows() -> void:
	_type_filter("sp")
	var speed : TreeRow = pane.tree._rows.get(_key("speed"))
	_type_filter("spe")
	_expect(speed != null and pane.tree._rows.get(_key("speed")) == speed, "narrowing the filter keeps the row")


# clearing or widening the filter shows the same rows again, none re-made
func _filter_widen_keeps_rows() -> void:
	_type_filter("")
	var before : Dictionary = pane.tree._rows.duplicate()
	_type_filter("sp")
	_type_filter("")
	var same : bool = before.size() == pane.tree._rows.size()
	for key : String in before:
		same = same and pane.tree._rows.get(key) == before[key]
	_expect(same and _shown().size() == 7, "cleared filter: same row objects, all shown (%d)" % _shown().size())


func _filter_enter_jumps() -> void:
	_type_filter("b")
	code_edit.set_caret_line(0)
	pane.filter.text_submitted.emit("b")
	await _frames(1)
	_expect(code_edit.get_caret_line() == 8, "Enter jumps to the first match (b, line 8): %d" % code_edit.get_caret_line())


func _escape_clears_only() -> void:
	_type_filter("sp")
	var escape : InputEventAction = InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	pane.filter.gui_input.emit(escape)
	_expect(pane.filter.text.is_empty() and _shown() == _expected() and _shown().size() == 7, "Esc clears the filter, every row back: %s" % _labels())


# rows hidden by the filter vs no rows at all
func _no_matches_text() -> void:
	_type_filter("zz")
	_expect(pane.empty_label.visible and pane.empty_label.text == "No matches", "filter hides every row: %s" % pane.empty_label.text)
	_type_filter("")
	_expect(not pane.empty_label.visible, "filter cleared: rows back")
	pane.set_document(null, null, "")
	_expect(pane.empty_label.text == "Nothing to outline", "no document: %s" % pane.empty_label.text)
	pane.set_document(code_edit, parser, "gd")


func _filter_survives_switch() -> void:
	_type_filter("go")
	var other : CodeEdit = CodeEdit.new()
	root.add_child(other)
	other.text = "func go():\n\tpass\nfunc stay():\n\tpass"
	pane.set_document(other, null, "gd")
	_expect(pane.filter.text == "go" and _labels() == "go", "filter kept on another document: %s" % _labels())
	pane.set_document(code_edit, parser, "gd")
	other.free()
	_type_filter("")


# files with no patterns don't lose rows inside a fold
func _fallback_folded() -> void:
	var plain : CodeEdit = CodeEdit.new()
	plain.line_folding = true
	root.add_child(plain)
	plain.text = "a:\n\tb:\n\t\tc"
	await _frames(1)
	plain.fold_line(0)
	pane.set_document(plain, null, "txt")
	_expect(_labels() == "a: b:", "folded fallback keeps its rows: %s" % _labels())
	pane.set_document(code_edit, parser, "gd")
	plain.free()


# Godot's own region check: the file's comment marker and the tags
func _region_rows() -> void:
	var plain : CodeEdit = CodeEdit.new()
	root.add_child(plain)
	plain.add_comment_delimiter("//", "", true)
	plain.set_code_region_tags("+", "-")
	plain.text = "//+ Top\nwords\n  //+ Inner part\n//-\n//-\n#+ not a comment here\n// + spaced is not a region"
	pane.set_document(plain, null, "txt")
	_expect(_labels() == "Top Inner part", "region rows from the editor: %s" % _labels())
	await _click(_shown()[1])
	_expect(plain.get_caret_line() == 2 and plain.get_caret_column() == 6, "region click jumps to its name (2, 6): (%d, %d)" % [plain.get_caret_line(), plain.get_caret_column()])
	pane.set_document(code_edit, parser, "gd")
	plain.free()


# hidden: the tree isn't rebuilt (no cost); shown again: caught up
func _hidden_skips_rebuild() -> void:
	pane.visible = false
	code_edit.insert_line_at(1, "func hidden_one():\n\tpass")
	pane.refresh()
	var skipped : bool = not _labels().contains("hidden_one")
	pane.visible = true
	_expect(skipped and _labels().contains("hidden_one"), "hidden skips the rebuild, shown catches up: %s" % _labels())
	code_edit.text = TEXT
	pane.refresh()


func _sort_toggle() -> void:
	pane.sorted = true
	_expect(_shown() == _expected(), "sorted rows follow Outline.sorted: %s" % [_shown()])
	var names : PackedStringArray = []
	for key : String in pane.tree.children_of(""):
		names.append(pane.tree._rows[key]._label)
	_expect(" ".join(names) == "hit MAX speed a Inner", "A→Z inside groups: %s" % " ".join(names))
	var config : ConfigFile = ConfigFile.new()
	config.load(LAYOUT)
	_expect(config.get_value("outline", "sorted", false) == true, "sorted saved")
	pane.sorted = false


func _empty_state() -> void:
	pane.set_document(null, null, "")
	_expect(pane.empty_label.visible and pane.tree.children_of("").is_empty(), "no document: empty")
	code_edit.text = "plain words"
	parser.update_finalized_regions()
	pane.set_document(code_edit, parser, "txt")
	_expect(pane.empty_label.visible, "nothing found: empty")
	code_edit.text = TEXT
	pane.set_document(code_edit, parser, "gd")
	_expect(not pane.empty_label.visible, "items: not empty")


func _file_tree_unchanged() -> void:
	var tree : AnimatedTree = AnimatedTree.new()
	tree.size = Vector2(200, 200)
	root.add_child(tree)
	tree.add_row("dir", "", "dir", true)
	await _frames(2)
	var clicked : Array = [false]
	tree.row_clicked.connect(func(_path : String) -> void: clicked[0] = true)
	tree._rows["dir"].gui_input.emit(_press(tree._rows["dir"].get_global_rect().get_center()))
	_expect(tree.is_open("dir") and not clicked[0], "file tree: a folder click still folds, no row_clicked")
	tree.free()


# helpers

func _click(key : String, at : Vector2 = Vector2(-1, -1)) -> void:
	var row : TreeRow = pane.tree._rows.get(key)
	if not row:
		_expect(false, "no row %s" % key)
		return
	await _frames(1)
	if at.x < 0:
		at = row._name.get_global_rect().get_center()
	row.gui_input.emit(_press(at))
	await _frames(1)


func _press(at : Vector2) -> InputEventMouseButton:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = at
	event.global_position = at
	return event


# the rows on show (the filter hides the others)
func _shown(parent : String = "") -> Array:
	var keys : Array = []
	for key : String in pane.tree.children_of(parent):
		if not pane.tree._blocks[key].visible:
			continue
		keys.append(key)
		keys.append_array(_shown(key))
	return keys


func _expected() -> Array:
	var items : Array[Outline.Item] = Outline.build(code_edit.text.split("\n"), "gd")
	if pane.sorted:
		items = Outline.sorted(items)
	var rows : Array[Dictionary] = Outline.rows(items)
	var shown : Dictionary[String, bool] = Outline.shown_keys(rows, pane.filter.text)
	return rows.filter(func(row : Dictionary) -> bool: return shown.has(row.key)).map(func(row : Dictionary) -> String: return row.key)


func _type_filter(text : String) -> void:
	pane.filter.text = text
	pane.filter.text_changed.emit(text)


# every shown row's name, in order
func _labels() -> String:
	return " ".join(_shown().map(func(key : String) -> String: return pane.tree._rows[key]._label))


func _key(name : String) -> String:
	for key : String in _expected():
		if key.ends_with(":" + name):
			return key
	return ""


func _frames(count : int) -> void:
	for i : int in count:
		await process_frame


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
