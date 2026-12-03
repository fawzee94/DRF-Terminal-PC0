class_name OutlinePane
extends VBoxContainer

# The active document's outline (see Outline) as a tree, with a filter
# bar under it. A click on a row puts the caret there, opening a fold
# that hides it. Rows are keyed by name, so typing keeps them in place;
# they rebuild whenever the document's box parser has parsed again
# (80 ms after typing pauses).

# constants
const SORT_GLYPH : String = ""
# one per Outline.Kind: region, signal, property, method, container
const KIND_GLYPHS : Array[String] = ["\uf02e", "", "", "", ""]

# regular variables
# A→Z inside each group; saved in layout.cfg
var sorted : bool = false:
	set = set_sorted
var _code_edit : CodeEdit
var _parser : RegionParser
var _extension : String = ""
# key → the item its row shows
var _items : Dictionary[String, Outline.Item] = {}
# the rows in the tree, in order: key → is a folder
var _shown : Dictionary[String, bool] = {}
# the same rows as Outline.rows gave them (the filter hides some)
var _rows : Array[Dictionary] = []
# a rebuild was skipped while hidden: done when shown again, sliding rows
# only if every skipped one would have
var _stale : bool = false
var _stale_animate : bool = true

# @onready variables
@onready var tree : AnimatedTree = %Tree
@onready var empty_label : Label = %EmptyLabel
@onready var sort_button : Button = %SortButton
# kept when the document changes
@onready var filter : LineEdit = %Filter

# overridden built-in virtual methods:

func _ready() -> void:
	sort_button.text = SORT_GLYPH
	EdgeFade.attach(tree)
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	sorted = config.get_value("outline", "sorted", false)
	connect_signals()
	_rebuild(false)
	visibility_changed.connect(_on_visibility_changed)


# signal handling

func connect_signals() -> void:
	sort_button.toggled.connect(set_sorted)
	tree.row_clicked.connect(_on_row_clicked)
	filter.text_changed.connect(_on_filter_changed)
	filter.text_submitted.connect(_on_filter_submitted)
	filter.gui_input.connect(_on_filter_gui_input)


# signal firing

func _on_visibility_changed() -> void:
	if _stale and is_visible_in_tree():
		_rebuild(_stale_animate)

func _on_row_clicked(key : String) -> void:
	_jump(_items.get(key))


func _on_filter_changed(_text : String) -> void:
	_apply_filter()


# Enter: the first row (in display order) whose name holds the text
func _on_filter_submitted(text : String) -> void:
	if text.is_empty():
		return
	for row : Dictionary in _rows:
		if row.item.name.findn(text) != -1:
			_jump(row.item)
			return


func _on_filter_gui_input(event : InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		filter.accept_event()
		filter.clear()
		_apply_filter()


# regular methods

# null code_edit: nothing to show. The parser's regions_updated rebuilds.
func set_document(code_edit : CodeEdit, parser : RegionParser, extension : String) -> void:
	# the same document again (another tab closed): the tree stays as it is
	if code_edit == _code_edit and parser == _parser and extension == _extension:
		return
	if is_instance_valid(_parser) and _parser.regions_updated.is_connected(refresh):
		_parser.regions_updated.disconnect(refresh)
	_code_edit = code_edit
	_parser = parser
	_extension = extension
	if is_instance_valid(parser):
		parser.regions_updated.connect(refresh)
	_rebuild(false)


func refresh() -> void:
	_rebuild(true)


func set_sorted(value : bool) -> void:
	var changed : bool = value != sorted
	sorted = value
	if not is_node_ready():
		return
	sort_button.set_pressed_no_signal(value)
	if changed:
		var config : ConfigFile = ConfigFile.new()
		config.load(SplitMemory.SETTINGS_PATH)
		config.set_value("outline", "sorted", value)
		config.save(SplitMemory.SETTINGS_PATH)
	_rebuild(false)


# private methods

# Same rows in the same order: only gone rows leave and new ones slide
# in; a row that gained its first child (or lost its last) is replaced
# with what's under it. Anything else (a new document, sorting, rows
# reordered): built again.
func _rebuild(animate : bool) -> void:
	if not is_visible_in_tree():
		_stale_animate = _stale_animate and animate
		_stale = true
		return
	_stale = false
	_stale_animate = true
	var rows : Array[Dictionary] = Outline.rows(_current_items())
	var shown : Dictionary[String, bool] = {}
	for row : Dictionary in rows:
		shown[row.key] = not row.item.children.is_empty()
	if animate and _keeps_order(shown):
		for key : String in _shown:
			if not shown.has(key) or shown[key] != _shown[key]:
				tree.remove_row(key)
		_add_new(rows, shown)
	else:
		tree.clear()
		_shown = {}
		_add_new(rows, shown)
	_shown = shown
	_items = {}
	for row : Dictionary in rows:
		_items[row.key] = row.item
	_rows = rows
	_apply_filter()


# the filter hides rows instead of removing them: clearing it is cheap
func _apply_filter() -> void:
	var shown : Dictionary[String, bool] = Outline.shown_keys(_rows, filter.text)
	for row : Dictionary in _rows:
		tree.set_row_hidden(row.key, not shown.has(row.key))
	empty_label.visible = shown.is_empty()
	# rows there but all filtered out, or none at all
	empty_label.text = "No matches" if not _rows.is_empty() else "Nothing to outline"
	tree.visible = not shown.is_empty()


func _current_items() -> Array[Outline.Item]:
	if not is_instance_valid(_code_edit):
		return []
	var lines : PackedStringArray = _code_edit.text.split("\n")
	var items : Array[Outline.Item] = Outline.build(lines, _extension, _code_edit.indent_size)
	items = Outline.with_regions(items, lines, _region_marks())
	return Outline.sorted(items) if sorted else items


# line → true where a region opens, false where one closes; Godot's own
# check, so it follows the tags and the file's comment markers
func _region_marks() -> Dictionary[int, bool]:
	var marks : Dictionary[int, bool] = {}
	for line : int in _code_edit.get_line_count():
		if _code_edit.is_line_code_region_start(line):
			marks[line] = true
		elif _code_edit.is_line_code_region_end(line):
			marks[line] = false
	return marks


# true when the rows both lists have are in the same order
func _keeps_order(shown : Dictionary[String, bool]) -> bool:
	var old_kept : Array = _shown.keys().filter(func(key : String) -> bool: return shown.has(key))
	var new_kept : Array = shown.keys().filter(func(key : String) -> bool: return _shown.has(key))
	return old_kept == new_kept


# adds the rows not shown yet, each at its place among its siblings
func _add_new(rows : Array[Dictionary], shown : Dictionary[String, bool]) -> void:
	var animate : bool = not _shown.is_empty()
	# parent key → how many of its rows came before
	var places : Dictionary[String, int] = {}
	for row : Dictionary in rows:
		var place : int = places.get(row.parent, 0)
		places[row.parent] = place + 1
		if tree.has_row(row.key):
			continue
		tree.add_row(row.key, row.parent, row.item.name, shown[row.key], place, animate)
		tree.set_row_glyph(row.key, KIND_GLYPHS[row.item.kind])
		if shown[row.key]:
			tree.set_open(row.key, true, false)


func _jump(item : Outline.Item) -> void:
	if not item or not is_instance_valid(_code_edit):
		return
	_show_line(item.line)
	_code_edit.set_caret_line(item.line)
	_code_edit.set_caret_column(item.column)
	_code_edit.center_viewport_to_caret()
	_code_edit.grab_focus()


# opens the folds hiding the line, outermost first
func _show_line(line : int) -> void:
	while _code_edit.get_visible_line_count_in_range(line, line) == 0:
		var fold : int = _fold_above(line)
		if fold < 0:
			return
		_code_edit.unfold_line(fold)


# the nearest shown folded line above: the fold that hides `line`
func _fold_above(line : int) -> int:
	for above : int in range(line - 1, -1, -1):
		if _code_edit.is_line_folded(above) and _code_edit.get_visible_line_count_in_range(above, above) > 0:
			return above
	return -1
