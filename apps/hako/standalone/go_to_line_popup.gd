class_name GoToLinePopup
extends PopupPanel

# One field over the code: type a line (or line:column), Enter jumps the
# CodeEdit there and closes; Esc or a click outside closes. Focus goes
# back to the code either way. Handed the CodeEdit each time it opens.

# constants
const WIDTH : float = 260.0
const NOT_A_LINE : Vector2i = Vector2i(-1, -1)

# regular variables
var _field : LineEdit
var _code_edit : CodeEdit

# static methods

# "120" or "120:8" (1-based) to a 0-based line and column; the line kept
# inside the document. NOT_A_LINE for anything else.
static func parse(text : String, line_count : int) -> Vector2i:
	var parts : PackedStringArray = text.strip_edges().split(":")
	if parts.size() > 2 or not parts[0].is_valid_int():
		return NOT_A_LINE
	if parts.size() == 2 and not parts[1].is_valid_int():
		return NOT_A_LINE
	var line : int = clampi(parts[0].to_int(), 1, maxi(line_count, 1)) - 1
	var column : int = maxi(parts[1].to_int() - 1, 0) if parts.size() == 2 else 0
	return Vector2i(line, column)


# overridden built-in virtual methods:

func _init() -> void:
	_field = LineEdit.new()
	_field.custom_minimum_size.x = WIDTH
	_field.text_changed.connect(_on_text_changed)
	_field.text_submitted.connect(_on_text_submitted)
	add_child(_field)
	popup_hide.connect(_on_popup_hide)


# signal firing

func _on_text_changed(text : String) -> void:
	var wrong : bool = not text.is_empty() and parse(text, 1) == NOT_A_LINE
	_field.theme_type_variation = &"WarningLineEdit" if wrong else &""


func _on_text_submitted(text : String) -> void:
	var target : Vector2i = parse(text, _code_edit.get_line_count())
	if target == NOT_A_LINE:
		return
	_code_edit.set_caret_line(target.x)
	# a column past the line's end stops at its end
	_code_edit.set_caret_column(target.y)
	_code_edit.center_viewport_to_caret()
	hide()


func _on_popup_hide() -> void:
	if is_instance_valid(_code_edit):
		_code_edit.grab_focus()


# regular methods

# at: the popup's top-left, in the window's coordinates
func open(code_edit : CodeEdit, at : Vector2i) -> void:
	_code_edit = code_edit
	_field.clear()
	_field.theme_type_variation = &""
	_field.placeholder_text = "Line %d of %d  ·  line[:column]" % [code_edit.get_caret_line() + 1, code_edit.get_line_count()]
	popup(Rect2i(at, Vector2i.ZERO))
	_field.grab_focus()
