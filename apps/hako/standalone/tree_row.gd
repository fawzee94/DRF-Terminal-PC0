class_name TreeRow
extends Button

# One row of an AnimatedTree: indent, folder arrow, a column (a file's
# capital extension like the file header, or a folder's glyph), the name
# (a file's without its extension), and an optional icon after it. A
# flat Button, so the theme styles it and PointerFeel makes it lift /
# squish like any button. Kept light (a big folder makes hundreds): the
# icon label only once there's an icon.

# constants
const FILE_GLYPH : String = "\uf016"
const FOLDER_GLYPH : String = "\uf07b"
const OPEN_FOLDER_GLYPH : String = "\uf07c"
const HINT_GLYPH : String = "\uf141"
# like the header: a file with no extension shows the file glyph, dimmed
const NO_EXTENSION : String = FILE_GLYPH
const COLUMN_LETTERS : int = 4

# static variables
# the column's width (COLUMN_LETTERS wide) per font and size, measured
# once and shared by every row; a new font or size measures again
static var _column_widths : Dictionary = {}

# regular variables
var path : String = ""
var is_folder : bool = false
var _depth : int = 0
var _is_open : bool = false
var _label : String = ""
var _hint : bool = false
# shown in the column instead of the extension / folder glyph
var _glyph : String = ""
var _line : HBoxContainer
var _indent : Control
var _arrow : TextureRect
var _column : Label
var _name : Label
var _icon : Label

# static methods

# A file's column: its capital extension, or the file glyph when it has none, as
# the file header shows it. Longer than COLUMN_LETTERS: cut, ending in
# "…" (JSONC → JSO…, so it can't pass for JSON). [text, has_extension]
static func column_text(file_name : String) -> Array:
	var extension : String = file_name.get_extension().to_upper()
	if extension.is_empty() or file_name.get_basename().is_empty():
		return [NO_EXTENSION, false]
	if extension.length() > COLUMN_LETTERS:
		extension = extension.left(COLUMN_LETTERS - 1) + "\u2026"
	return [extension, true]


static func shown_name(file_name : String) -> String:
	return file_name.get_basename() if column_text(file_name)[1] else file_name


# overridden built-in virtual methods:

func _init() -> void:
	theme_type_variation = &"TreeRow"
	focus_mode = FOCUS_NONE
	_line = HBoxContainer.new()
	_line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# a Button doesn't size itself by its children, so the row follows the line
	_line.minimum_size_changed.connect(func() -> void: custom_minimum_size.y = _line.get_combined_minimum_size().y)
	add_child(_line)
	_indent = Control.new()
	_arrow = TextureRect.new()
	_arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_column = Label.new()
	_column.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_column.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_column.size_flags_vertical = SIZE_FILL
	_name = Label.new()
	_name.theme_type_variation = &"TreeRowLabel"
	for part : Control in [_line, _indent, _arrow, _column, _name]:
		part.mouse_filter = MOUSE_FILTER_IGNORE
		if part != _line:
			_line.add_child(part)


func _notification(what : int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_refresh()


# regular methods

func setup(row_path : String, label : String, folder : bool, depth : int) -> void:
	path = row_path
	is_folder = folder
	_depth = depth
	_label = label
	# files keep an invisible arrow so their names line up with folders'
	_arrow.self_modulate.a = 1.0 if folder else 0.0
	_refresh()


func set_open_look(is_open : bool) -> void:
	_is_open = is_open
	_arrow.texture = get_theme_icon(&"arrow" if is_open else &"arrow_collapsed", &"Tree")
	if _hint:
		_column.text = HINT_GLYPH
		_column.theme_type_variation = &"TreeRowGlyph"
		_name.text = _label
	elif not _glyph.is_empty():
		_column.text = _glyph
		_column.theme_type_variation = &"TreeRowGlyph"
		_name.text = _label
	elif is_folder:
		_column.text = OPEN_FOLDER_GLYPH if is_open else FOLDER_GLYPH
		_column.theme_type_variation = &"TreeRowGlyph"
		_name.text = _label
	else:
		var column : Array = column_text(_label)
		_column.text = column[0]
		_column.theme_type_variation = &"TreeRowExt" if column[1] else &"TreeRowExtDim"
		_name.text = shown_name(_label)
		# a cut extension: the full name on hover
		tooltip_text = _label if _column.text.ends_with("\u2026") else ""


func set_label(label : String) -> void:
	_label = label
	set_open_look(_is_open)


# A glyph in the column, the label shown as it is (not a file name).
func set_glyph(glyph : String) -> void:
	_glyph = glyph
	set_open_look(_is_open)


# the indent and the folder arrow, left of the column
func is_on_arrow(global_point : Vector2) -> bool:
	return global_point.x <= _arrow.get_global_rect().end.x


# Not a file or folder but a note (e.g. "350 more"): ⋯ and small text.
func set_hint() -> void:
	_hint = true
	_name.theme_type_variation = &"TreeHintLabel"
	set_open_look(_is_open)


func set_icon(glyph : String) -> void:
	if _icon == null:
		if glyph.is_empty():
			return
		_icon = Label.new()
		_icon.theme_type_variation = &"TreeRowLabel"
		_icon.mouse_filter = MOUSE_FILTER_IGNORE
		_line.add_child(_icon)
	_icon.text = glyph
	_icon.visible = glyph != ""


# the name's look (e.g. unsaved); the column keeps its own
func set_label_style(variation : StringName) -> void:
	_name.theme_type_variation = variation if variation != &"" else &"TreeRowLabel"


# private methods

# indent and arrow come from the theme, so they're redone when it changes
func _refresh() -> void:
	_indent.custom_minimum_size.x = _depth * get_theme_constant(&"item_margin", &"Tree")
	if is_inside_tree():
		_column.custom_minimum_size.x = _column_width()
	set_open_look(_is_open)


func _column_width() -> float:
	var font : Font = get_theme_font(&"font", &"TreeRowExt")
	var size : int = get_theme_font_size(&"font_size", &"TreeRowExt")
	# the bold font is a variation of the app font: a new app font keeps
	# the variation but changes the widths, so its base is part of the key
	var base : Font = font.base_font if font is FontVariation else null
	var key : Array = [font, base, size]
	if not _column_widths.has(key):
		_column_widths[key] = font.get_string_size("W".repeat(COLUMN_LETTERS), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return _column_widths[key]
