class_name CurrentFileLabel
extends HBoxContainer

# signals
signal clicked

# constants
# no extension: the file glyph, like the sidebar tree
const NO_EXTENSION : String = TreeRow.FILE_GLYPH
const WARNING_GLYPH : String = "\U0F0026"

# regular variables
@onready var ext_label : Label = $ExtLabel
@onready var dot_label : Label = $DotLabel
@onready var name_label : Label = $NameLabel
# after the name: shown with a warning, which is its tooltip
var warning_label : Label = Label.new()

# overridden built-in virtual methods:

func _ready() -> void:
	warning_label.text = WARNING_GLYPH
	warning_label.theme_type_variation = &"WarningIcon"
	warning_label.size_flags_vertical = SIZE_SHRINK_CENTER
	# hovered for its tooltip, clicks still reach the label
	warning_label.mouse_filter = MOUSE_FILTER_PASS
	warning_label.visible = false
	add_child(warning_label)
	_align_middles()
	resized.connect(_fit_name)
	# a user of the label may give the name another size (the info strip)
	name_label.theme_changed.connect(_align_middles)


func _notification(what : int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_align_middles()
		_fit_name()


func _gui_input(event : InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()


# regular methods

func show_path(path : String) -> void:
	var file : String = path.get_file()
	var extension : String = file.get_extension()
	var has_extension : bool = not extension.is_empty() and not file.get_basename().is_empty()

	ext_label.text = extension.to_upper() if has_extension else NO_EXTENSION
	ext_label.modulate.a = 1.0 if has_extension else 0.5
	name_label.text = file.get_basename() if has_extension else file
	_fit_name()


# "" hides the mark
func set_warning(text : String) -> void:
	warning_label.tooltip_text = text
	warning_label.visible = not text.is_empty()
	_fit_name()


func set_unsaved(unsaved : bool, color : Color) -> void:
	if unsaved:
		name_label.add_theme_color_override("font_color", color)
	else:
		name_label.remove_theme_color_override("font_color")


# private methods

# The name is as wide as its text, so the mark sits right after it; on a
# row too narrow it gets what's left and trims with … (a label that
# trims asks for no width itself, so it's given one).
func _fit_name() -> void:
	if not is_node_ready():
		return
	var font : Font = name_label.get_theme_font("font")
	var text_width : float = font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.get_theme_font_size("font_size")).x
	var others : float = 0.0
	var shown : int = 0
	for child : Control in get_children():
		if child.visible:
			shown += 1
			if child != name_label:
				others += child.get_combined_minimum_size().x
	var room : float = size.x - others - get_theme_constant("separation") * (shown - 1)
	name_label.custom_minimum_size.x = clampf(text_width, 0.0, maxf(room, 0.0))


# capitals of the extension and the dot share the vertical middle of the
# name's capitals, whatever the fonts and sizes
func _align_middles() -> void:
	var target : float = _middle_from_top(name_label, "H")
	_shift_down(ext_label, target - _middle_from_top(ext_label, "H"))
	_shift_down(dot_label, target - _middle_from_top(dot_label, "•"))


# padded to the name's height so every label centers the same way
func _shift_down(label : Label, amount : float) -> void:
	var font : Font = label.get_theme_font("font")
	var line_height : float = font.get_height(label.get_theme_font_size("font_size"))
	var box : StyleBoxEmpty = StyleBoxEmpty.new()
	box.content_margin_top = amount
	box.content_margin_bottom = name_label.get_minimum_size().y - amount - line_height
	label.add_theme_stylebox_override("normal", box)


func _middle_from_top(label : Label, character : String) -> float:
	var font : Font = label.get_theme_font("font")
	var size : int = label.get_theme_font_size("font_size")
	return font.get_ascent(size) - _ink_middle_above_baseline(font, size, character)


func _ink_middle_above_baseline(font : Font, size : int, character : String) -> float:
	var server : TextServer = TextServerManager.get_primary_interface()
	var code : int = character.unicode_at(0)
	for rid : RID in font.get_rids():
		if server.font_has_char(rid, code):
			var glyph : int = server.font_get_glyph_index(rid, size, code, 0)
			server.font_render_glyph(rid, Vector2i(size, 0), glyph)
			var offset : Vector2 = server.font_get_glyph_offset(rid, Vector2i(size, 0), glyph)
			var ink : Vector2 = server.font_get_glyph_size(rid, Vector2i(size, 0), glyph)
			return -(offset.y + ink.y / 2.0)
	return font.get_ascent(size) / 2.0
