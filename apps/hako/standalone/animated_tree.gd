class_name AnimatedTree
extends ScrollContainer

# A tree made of real rows (TreeRow), so it can move: a folder's
# children sit in a Reveal that slides open / closed, and every row sits
# in its own Reveal so adding / removing slides too. The rows below
# follow because they're ordinary layout. Rows are keyed by a path the
# owner picks; "" is the top level.

# signals
signal folder_toggled(path : String, is_open : bool)
# fired before a folder slides open: rows added now slide in with it
signal folder_opening(path : String)
# a plain left click on a file (Ctrl / Shift clicks only select)
signal row_clicked(path : String)
# double-click on a file, or Enter: the selected files
signal rows_activated(paths : Array[String])
# double-click on a folder, or Enter with a folder selected and no files
signal folder_activated(path : String)
signal row_middle_clicked(path : String)
# `at` is the click's screen position, for a menu
signal row_right_clicked(path : String, at : Vector2)
signal selection_changed
signal dropped(path : String, data : Variant)


# @export variables
# on: a click on a folder's name is a row_clicked; only its arrow folds it
@export var toggle_on_arrow_only : bool = false

# regular variables
# handed in by the owner: func(path : String, data : Variant) -> bool;
# unset, nothing can be dropped
var can_drop : Callable
var _content : VBoxContainer
# path → TreeRow
var _rows : Dictionary = {}
# path → the Reveal holding the row (and its children)
var _blocks : Dictionary = {}
# folder path → the Reveal around its children
var _folds : Dictionary = {}
# folder path ("" = top) → the box its children's blocks go in
var _boxes : Dictionary = {}
var _depths : Dictionary = {}
# path → true, for the selected rows
var _selected : Dictionary = {}
# where a Shift-click range starts: the last plain / Ctrl-clicked row
var _anchor : String = ""
# the row outlined while something is dragged over it
var _drop_row : TreeRow

# overridden built-in virtual methods:

func _init() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	focus_mode = FOCUS_ALL
	_content = _new_box()
	_content.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(_content)
	_boxes[""] = _content


func _notification(what : int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_drop_row(null)


func _gui_input(event : InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or _selected.is_empty():
		return
	var current : String = selected().back()
	match event.keycode:
		KEY_DOWN, KEY_UP:
			var rows : Array[String] = _visible_rows()
			var step : int = 1 if event.keycode == KEY_DOWN else -1
			select(rows[clampi(rows.find(current) + step, 0, rows.size() - 1)])
		KEY_RIGHT:
			if _folds.has(current) and not is_open(current):
				set_open(current, true)
			elif is_open(current) and not children_of(current).is_empty():
				select(children_of(current)[0])
		KEY_LEFT:
			if is_open(current):
				set_open(current, false)
			elif _parent_of(current) != "":
				select(_parent_of(current))
		KEY_ENTER, KEY_KP_ENTER:
			_activate(selected())
		_:
			return
	accept_event()
	ensure_control_visible(_rows[selected().back()])


# signal firing

# Drags over a row are forwarded here (set_drag_forwarding).
func _row_can_drop(_at : Vector2, data : Variant, row : TreeRow) -> bool:
	var ok : bool = _rows.get(row.path) == row and can_drop.is_valid() and can_drop.call(row.path, data)
	_set_drop_row(row if ok else null)
	return ok


func _row_drop(_at : Vector2, data : Variant, row : TreeRow) -> void:
	_set_drop_row(null)
	dropped.emit(row.path, data)


# Mouse clicks arrive here from each row, before the Button acts on them.
func _on_row_gui_input(event : InputEvent, row : TreeRow) -> void:
	# a row sliding out is already forgotten: it takes no clicks
	if not event is InputEventMouseButton or not event.pressed or _rows.get(row.path) != row:
		return
	# rows can't take focus, so the tree takes it for the arrow keys
	grab_focus()
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		row_middle_clicked.emit(row.path)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		# a row outside the selection becomes the selection; inside, it's kept
		if not _selected.has(row.path):
			select(row.path)
		row_right_clicked.emit(row.path, event.global_position)
	elif event.button_index != MOUSE_BUTTON_LEFT:
		return
	elif event.double_click:
		# the first press of the double-click already selected / toggled;
		# it hit another row (one that slid away): this one wasn't meant
		if row.path != _anchor:
			return
		if row.is_folder:
			folder_activated.emit(row.path)
		else:
			_set_selection([row.path])
			_activate([row.path])
	elif event.ctrl_pressed:
		_anchor = row.path
		var paths : Array[String] = selected()
		if _selected.has(row.path):
			paths.erase(row.path)
		else:
			paths.append(row.path)
		_set_selection(paths)
	elif event.shift_pressed:
		_set_selection(_range(_anchor if _rows.has(_anchor) else row.path, row.path))
	else:
		_anchor = row.path
		_set_selection([row.path])
		if row.is_folder and (not toggle_on_arrow_only or row.is_on_arrow(event.global_position)):
			set_open(row.path, not is_open(row.path))
		else:
			row_clicked.emit(row.path)


# regular methods

func add_row(path : String, parent_path : String, label : String, is_folder : bool, index : int = -1, animate : bool = true) -> void:
	var row : TreeRow = TreeRow.new()
	row.setup(path, label, is_folder, _depths.get(parent_path, -1) + 1)
	row.gui_input.connect(_on_row_gui_input.bind(row))
	row.set_drag_forwarding(Callable(), _row_can_drop.bind(row), _row_drop.bind(row))
	row.mouse_exited.connect(func() -> void: if _drop_row == row: _set_drop_row(null))
	var block : Reveal = Reveal.new()
	block.set_meta(&"path", path)
	# a file's row sits in its block directly; a folder stacks its row
	# over the box of its children
	if not is_folder:
		block.add_child(row)
	else:
		var stack : VBoxContainer = _new_box()
		block.add_child(stack)
		stack.add_child(row)
		var fold : Reveal = Reveal.new()
		var children : VBoxContainer = _new_box()
		fold.add_child(children)
		stack.add_child(fold)
		fold.set_open_now(false)
		_folds[path] = fold
		_boxes[path] = children
	_rows[path] = row
	_blocks[path] = block
	_depths[path] = _depths.get(parent_path, -1) + 1
	_insert(block, parent_path, index)
	var slides : bool = animate and is_inside_tree() and (parent_path == "" or is_open(parent_path))
	block.set_open_now(not slides)
	if slides:
		block.slide(true)


# Removes the row and everything under it; gone from every lookup at once.
func remove_row(path : String, animate : bool = true) -> void:
	if not _blocks.has(path):
		return
	var block : Reveal = _blocks[path]
	var had_selection : int = _selected.size()
	_forget(path)
	if _selected.size() != had_selection:
		selection_changed.emit()
	if animate and block.is_visible_in_tree():
		block.slide(false)
		block.settled.connect(func(_open : bool) -> void: block.queue_free(), CONNECT_ONE_SHOT)
	else:
		block.queue_free()


func set_open(path : String, to_open : bool, animate : bool = true) -> void:
	if not _folds.has(path) or is_open(path) == to_open:
		return
	if to_open:
		folder_opening.emit(path)
	var fold : Reveal = _folds[path]
	if animate and is_inside_tree():
		fold.slide(to_open)
	else:
		fold.set_open_now(to_open)
	_rows[path].set_open_look(to_open)
	folder_toggled.emit(path, to_open)


func is_open(path : String) -> bool:
	return _folds.has(path) and _folds[path].is_open


func has_row(path : String) -> bool:
	return _rows.has(path)


# In shown order; rows sliding out are already left out.
func children_of(path : String) -> Array[String]:
	var paths : Array[String] = []
	if not _boxes.has(path):
		return paths
	for block : Node in _boxes[path].get_children():
		var child : String = block.get_meta(&"path")
		if _blocks.get(child) == block:
			paths.append(child)
	return paths


func open_folders() -> Array[String]:
	var paths : Array[String] = []
	for path : String in _folds:
		if is_open(path):
			paths.append(path)
	return paths


# In shown order.
func selected() -> Array[String]:
	var paths : Array[String] = []
	paths.assign(_shown_rows().filter(func(path : String) -> bool: return _selected.has(path)))
	return paths


func deselect_all() -> void:
	_set_selection([])


# Selects only this row.
func select(path : String) -> void:
	_anchor = path
	_set_selection([path])


func set_row_icon(path : String, glyph : String) -> void:
	if _rows.has(path):
		_rows[path].set_icon(glyph)


func set_row_glyph(path : String, glyph : String) -> void:
	if _rows.has(path):
		_rows[path].set_glyph(glyph)


# a hidden row (and everything under it) takes no space but stays in the
# tree, so showing it again costs nothing
func set_row_hidden(path : String, hidden : bool) -> void:
	if _blocks.has(path):
		_blocks[path].visible = not hidden


func set_row_tooltip(path : String, text : String) -> void:
	if _rows.has(path):
		_rows[path].tooltip_text = text


func set_row_label(path : String, label : String) -> void:
	if _rows.has(path):
		_rows[path].set_label(label)


func set_row_hint(path : String) -> void:
	if _rows.has(path):
		_rows[path].set_hint()


# &"" puts the name back to the plain look
func set_row_label_style(path : String, variation : StringName) -> void:
	if _rows.has(path):
		_rows[path].set_label_style(variation)


# Opens every folder above the row, selects it and scrolls to it.
func reveal(path : String) -> void:
	if not _rows.has(path):
		return
	var opened : Reveal = null
	var folder : String = _parent_of(path)
	while folder != "":
		if not is_open(folder):
			set_open(folder, true)
			opened = _folds[folder]
		folder = _parent_of(folder)
	select(path)
	if opened and opened.is_sliding():
		await opened.settled
	# one frame for the containers to lay the new heights out
	await get_tree().process_frame
	if _rows.has(path):
		ensure_control_visible(_rows[path])


func clear() -> void:
	for path : String in children_of(""):
		remove_row(path, false)


# private methods

func _insert(block : Reveal, parent_path : String, index : int) -> void:
	var box : VBoxContainer = _boxes[parent_path]
	# at the end: no need to look at the siblings
	if index < 0:
		box.add_child(block)
		return
	var siblings : Array[String] = children_of(parent_path)
	box.add_child(block)
	if index >= 0 and index < siblings.size():
		box.move_child(block, _blocks[siblings[index]].get_index())


func _forget(path : String) -> void:
	for child : String in children_of(path):
		_forget(child)
	for lookup : Dictionary in [_rows, _blocks, _folds, _boxes, _depths, _selected]:
		lookup.erase(path)


func _set_selection(paths : Array[String]) -> void:
	var before : Dictionary = _selected.duplicate()
	_selected.clear()
	for path : String in paths:
		if _rows.has(path):
			_selected[path] = true
	for path : String in _rows:
		_paint(_rows[path])
	if before != _selected:
		selection_changed.emit()


func _set_drop_row(row : TreeRow) -> void:
	var old : TreeRow = _drop_row
	_drop_row = row
	for each : TreeRow in [old, row]:
		if is_instance_valid(each):
			_paint(each)


func _paint(row : TreeRow) -> void:
	if row == _drop_row:
		row.theme_type_variation = &"TreeRowDropTarget"
	elif _selected.has(row.path):
		row.theme_type_variation = &"TreeRowSelected"
	else:
		row.theme_type_variation = &"TreeRow"


func _activate(paths : Array[String]) -> void:
	var files : Array[String] = []
	files.assign(paths.filter(func(path : String) -> bool: return not _folds.has(path)))
	if not files.is_empty():
		rows_activated.emit(files)
	elif not paths.is_empty():
		folder_activated.emit(paths.back())


# The rows between two (both included), through the rows a person sees.
func _range(from : String, to : String) -> Array[String]:
	var rows : Array[String] = _visible_rows()
	var start : int = rows.find(from)
	var end : int = rows.find(to)
	return rows.slice(mini(start, end), maxi(start, end) + 1)


# Every row in order, skipping what's inside closed folders.
func _visible_rows(parent : String = "") -> Array[String]:
	var rows : Array[String] = []
	for path : String in children_of(parent):
		if not _blocks[path].visible:
			continue
		rows.append(path)
		if is_open(path):
			rows.append_array(_visible_rows(path))
	return rows


# Every row in order, closed folders' contents included.
func _shown_rows(parent : String = "") -> Array[String]:
	var rows : Array[String] = []
	for path : String in children_of(parent):
		rows.append(path)
		rows.append_array(_shown_rows(path))
	return rows


func _parent_of(path : String) -> String:
	for folder : String in _boxes:
		if children_of(folder).has(path):
			return folder
	return ""


func _new_box() -> VBoxContainer:
	var box : VBoxContainer = VBoxContainer.new()
	box.theme_type_variation = &"TreeRowBox"
	return box
