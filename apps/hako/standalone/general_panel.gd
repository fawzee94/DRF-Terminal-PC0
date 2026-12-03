class_name GeneralPanel
extends VBoxContainer

# signals
signal changed

# constants
const TOGGLES : Array[Dictionary] = [
	{"id": "draw_scrollbar", "glyph": "󰮹", "label": "Scrollbar"},
	{"id": "draw_minimap", "glyph": "󰍍", "label": "Minimap"},
	{"id": "line_numbers", "glyph": "󰉻", "label": "Line numbers"},
	{"id": "fold_gutter", "glyph": "󰕏", "label": "Fold gutter"},
	{"id": "draw_spaces", "glyph": "󱁐", "label": "Show spaces"},
	{"id": "draw_tabs", "glyph": "󰌒", "label": "Show tabs"},
	{"id": "wrap_text", "glyph": "󰖶", "label": "Wrap text"},
	{"id": "match_brackets", "glyph": "󰅩", "label": "Match brackets"},
	{"id": "middle_mouse_paste", "glyph": "󰍽", "label": "Middle mouse paste"},
	{"id": "line_guide_visible", "glyph": "\U0F046D", "label": "Line guide"},
	{"id": "indent_use_spaces", "glyph": "󱁐", "label": "Indent with spaces"},
	{"id": "auto_reload", "glyph": "󰑓", "label": "Auto reload"},
	{"id": "sidebar_right", "glyph": "\U0F06FE", "label": "Sidebar on the right"},
	{"id": "toolbar_top", "glyph": "\U0F1513", "label": "Toolbar on top"},
	{"id": "print_dark", "glyph": "\U0F042A", "label": "Dark print page"},
]
const MINIMAP_WIDTH_LIMITS : Vector2i = Vector2i(20, 300)
const INDENT_SIZE_LIMITS : Vector2i = Vector2i(1, 8)
const LINE_GUIDE_LIMITS : Vector2i = Vector2i(0, 200)

# regular variables
var settings : GeneralSettings:
	set(value):
		settings = value
		_show_values()
var _toggles : Dictionary[String, CheckBox] = {}
var _minimap_width : SpinBox
var _indent_size : SpinBox
var _line_guide : SpinBox
var _region_start : LineEdit
var _region_end : LineEdit

# overridden built-in virtual methods:

func _ready() -> void:
	for toggle : Dictionary in TOGGLES:
		add_child(_make_toggle(toggle))
	_minimap_width = _make_spin_box("minimap_width", MINIMAP_WIDTH_LIMITS)
	add_child(_make_row("Minimap width", _minimap_width))
	_indent_size = _make_spin_box("indent_size", INDENT_SIZE_LIMITS)
	add_child(_make_row("Indent size", _indent_size))
	_line_guide = _make_spin_box("line_guide", LINE_GUIDE_LIMITS)
	add_child(_make_row("Line guide column", _line_guide))
	add_child(_make_row("Region tags (start / end)", _make_region_tags()))


# signal firing

func _on_value_changed(id : String, value : Variant) -> void:
	settings.set_value(id, value)
	changed.emit()


func _on_region_tags_edited(_text : String = "") -> void:
	if _region_start.text.is_empty() or _region_end.text.is_empty():
		return
	settings.set_value("region_start", _region_start.text)
	settings.set_value("region_end", _region_end.text)
	changed.emit()


# private methods

func _make_toggle(toggle : Dictionary) -> CheckBox:
	var checkbox : CheckBox = CheckBox.new()
	checkbox.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	checkbox.toggled.connect(func(pressed : bool): _on_value_changed(toggle.id, pressed))
	var pinnable : Pinnable = Pinnable.new()
	pinnable.id = toggle.id
	pinnable.glyph = toggle.glyph
	pinnable.label = toggle.label
	checkbox.add_child(pinnable)
	_toggles[toggle.id] = checkbox
	checkbox.add_to_group(SettingsView.ROW_GROUP)
	return checkbox


func _make_row(text : String, control : Control) -> VBoxContainer:
	var row : VBoxContainer = VBoxContainer.new()
	row.add_child(_make_label(text))
	row.add_child(control)
	row.add_to_group(SettingsView.ROW_GROUP)
	return row


func _make_label(text : String) -> Label:
	var label : Label = Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _make_spin_box(id : String, limits : Vector2i) -> SpinBox:
	var spin_box : SpinBox = SpinBox.new()
	spin_box.min_value = limits.x
	spin_box.max_value = limits.y
	spin_box.get_line_edit().theme_type_variation = &"SmallSpinBoxLineEdit"
	spin_box.value_changed.connect(func(number : float): _on_value_changed(id, int(number)))
	return spin_box


func _make_region_tags() -> HBoxContainer:
	var line : HBoxContainer = HBoxContainer.new()
	_region_start = _make_tag_field()
	_region_end = _make_tag_field()
	line.add_child(_region_start)
	line.add_child(_region_end)
	return line


func _make_tag_field() -> LineEdit:
	var field : LineEdit = LineEdit.new()
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.text_submitted.connect(_on_region_tags_edited)
	field.focus_exited.connect(_on_region_tags_edited)
	return field


func _show_values() -> void:
	for id : String in _toggles:
		_toggles[id].set_pressed_no_signal(settings.get_value(id))
	_minimap_width.set_value_no_signal(settings.get_value("minimap_width"))
	_indent_size.set_value_no_signal(settings.get_value("indent_size"))
	_line_guide.set_value_no_signal(settings.get_value("line_guide"))
	_region_start.text = settings.get_value("region_start")
	_region_end.text = settings.get_value("region_end")
