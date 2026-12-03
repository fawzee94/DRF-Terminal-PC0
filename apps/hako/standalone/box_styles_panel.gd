class_name BoxStylesPanel
extends VBoxContainer

# Boxes settings: a Caret box block (Fill, Fill alpha, Border alpha), a block per
# region kind with Border, Border alpha, Border from syntax, Fill, Fill
# alpha, Corners and Include header (not for comments) rows, each with its own reset,
# and "Reset to defaults" at the bottom.
# A block's title is handed in through `titles` (the kind's tick), or a
# plain label if none.

# constants
const LABELS : Dictionary[String, String] = {
	BoxStyles.BORDER: "Border",
	BoxStyles.SYNTAX: "Border from syntax",
	BoxStyles.FILL: "Fill",
	BoxStyles.CORNERS: "Corners",
	BoxStyles.BORDER_ALPHA: "Border alpha",
	BoxStyles.FILL_ALPHA: "Fill alpha",
	BoxStyles.HEADER: "Include header",
}
const TOOLTIPS : Dictionary[String, String] = {
	BoxStyles.SYNTAX: "Border takes the colour of the region's first word (plain words keep the Border colour)",
	BoxStyles.HEADER: "The box holds the line that opens the region too",
}

# regular variables
var sidebar : Control
var titles : Dictionary[String, Control] = {}
var styles : BoxStyles = BoxStyles.new()
var _inputs : Dictionary[String, Control] = {}

# overridden built-in virtual methods:

func _ready() -> void:
	styles.load_saved()
	if styles.has_caret():
		add_child(_make_caret_block())
	for kind_name : String in styles.kinds():
		add_child(_make_block(kind_name))
	add_child(_make_reset_all_button())


# signal firing

func _on_reset(kind_name : String, id : String) -> void:
	styles.reset(kind_name, id)
	_show(kind_name, id)


func _on_reset_all() -> void:
	styles.reset_all()
	for kind_name : String in styles.kinds():
		for id : String in styles.ids(kind_name):
			_show(kind_name, id)
	if styles.has_caret():
		for id : String in BoxStyles.CARET_IDS:
			_show(BoxStyles.CARET, id)


# private methods

# Fill, Fill alpha and Border alpha rows for the box around the caret, whatever its kind
func _make_caret_block() -> VBoxContainer:
	var block : VBoxContainer = VBoxContainer.new()
	block.name = "CaretBlock"
	block.add_to_group(SettingsView.ROW_GROUP)
	var title : Label = Label.new()
	title.text = "Caret box"
	title.tooltip_text = "The innermost box around the caret"
	title.mouse_filter = MOUSE_FILTER_PASS
	block.add_child(title)
	for id : String in BoxStyles.CARET_IDS:
		block.add_child(_make_line(BoxStyles.CARET, id))
	return block

# the whole block is one filter row, so "border" shows every kind's block
func _make_block(kind_name : String) -> VBoxContainer:
	var block : VBoxContainer = VBoxContainer.new()
	block.add_to_group(SettingsView.ROW_GROUP)
	block.add_child(_make_block_title(kind_name))
	for id : String in styles.ids(kind_name):
		block.add_child(_make_line(kind_name, id))
	return block


func _make_block_title(kind_name : String) -> Control:
	if kind_name in titles:
		return titles[kind_name]
	var label : Label = Label.new()
	label.text = kind_name
	return label


func _make_line(kind_name : String, id : String) -> HBoxContainer:
	var line : HBoxContainer = HBoxContainer.new()
	var label : Label = Label.new()
	label.text = LABELS[id]
	label.theme_type_variation = &"SmallLabel"
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(label)
	var input : Control
	match id:
		BoxStyles.CORNERS, BoxStyles.BORDER_ALPHA, BoxStyles.FILL_ALPHA:
			input = _make_number_input(kind_name, id)
		BoxStyles.SYNTAX, BoxStyles.HEADER:
			input = _make_check_input(kind_name, id)
		_:
			input = _make_color_input(kind_name, id)
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	_inputs[_key(kind_name, id)] = input
	line.add_child(input)
	line.add_child(_make_reset_button(kind_name, id))
	_show(kind_name, id)
	return line


func _make_color_input(kind_name : String, id : String) -> ColorPickerButton:
	var picker : ColorPickerButton = ThemePanel.make_color_picker(sidebar)
	picker.color_changed.connect(func(color : Color): styles.set_value(kind_name, id, color))
	return picker


func _make_check_input(kind_name : String, id : String) -> CheckBox:
	var checkbox : CheckBox = CheckBox.new()
	checkbox.tooltip_text = TOOLTIPS[id]
	checkbox.toggled.connect(func(pressed : bool):
		styles.set_value(kind_name, id, pressed)
		_show_border_lock(kind_name))
	return checkbox


func _make_number_input(kind_name : String, id : String) -> SpinBox:
	var spin_box : SpinBox = SpinBox.new()
	var is_alpha : bool = id in [BoxStyles.BORDER_ALPHA, BoxStyles.FILL_ALPHA]
	var limits : Vector2i = Vector2i(0, 100) if is_alpha else ThemePanel.LIMITS["radius"]
	spin_box.min_value = limits.x
	spin_box.max_value = limits.y
	if is_alpha:
		spin_box.suffix = "%"
	# whole numbers for corners and the caret border alpha (a theme constant)
	var whole : bool = not is_alpha or (kind_name == BoxStyles.CARET and id == BoxStyles.BORDER_ALPHA)
	spin_box.step = 1.0 if whole else 0.1
	ThemePanel.use_small_text(spin_box)
	spin_box.value_changed.connect(func(number : float): styles.set_value(kind_name, id, int(number) if whole else number))
	return spin_box


func _make_reset_button(kind_name : String, id : String) -> Button:
	var button : Button = Button.new()
	button.text = ThemePanel.RESET_GLYPH
	button.tooltip_text = "Reset"
	button.theme_type_variation = &"SmallButton"
	button.pressed.connect(_on_reset.bind(kind_name, id))
	return button


func _make_reset_all_button() -> Button:
	var button : Button = Button.new()
	button.text = ThemePanel.RESET_GLYPH + " Reset to defaults"
	button.tooltip_text = "Bring back the theme's box colours and corners"
	button.theme_type_variation = &"TinyButton"
	button.size_flags_horizontal = SIZE_SHRINK_END
	button.pressed.connect(_on_reset_all)
	return button


func _show(kind_name : String, id : String) -> void:
	var input : Control = _inputs[_key(kind_name, id)]
	if input is ColorPickerButton:
		input.color = styles.current(kind_name, id)
	elif input is CheckBox:
		input.set_pressed_no_signal(styles.current(kind_name, id))
		_show_border_lock(kind_name)
	else:
		input.set_value_no_signal(styles.current(kind_name, id))


# the Border picker only matters while the border isn't taken from syntax
func _show_border_lock(kind_name : String) -> void:
	var picker : ColorPickerButton = _inputs.get(_key(kind_name, BoxStyles.BORDER))
	if picker:
		picker.disabled = styles.current(kind_name, BoxStyles.SYNTAX)


func _key(kind_name : String, id : String) -> String:
	return kind_name + "/" + id
