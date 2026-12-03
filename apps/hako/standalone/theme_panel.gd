class_name ThemePanel
extends VBoxContainer

# constants
const RESET_GLYPH : String = ""
const COLOR_SLOT : String = "color"
const FONT_SLOTS : Array[String] = ["app_font", "code_font"]
const POPUP_GAP : int = 8
const ZOOM_ID : String = "code_size"
const LIMITS : Dictionary[String, Vector2i] = {
	"radius": Vector2i(0, 32),
	"default_size": Vector2i(8, 40),
	"size": Vector2i(8, 40),
	"code_size": Vector2i(8, 40),
	"guide_alpha": Vector2i(0, 100),
}

# regular variables
@onready var rows_box : VBoxContainer = %ThemeRows
@onready var reset_all_button : Button = %ResetThemeButton
var values : ThemeValues = ThemeValues.new()
var _inputs : Dictionary[String, Control] = {}

# static methods

# A colour picker styled like the Theme rows; its popup opens beside
# `sidebar` so it doesn't cover the settings.
static func make_color_picker(sidebar : Control) -> ColorPickerButton:
	var picker : ColorPickerButton = ColorPickerButton.new()
	picker.edit_alpha = false
	picker.get_picker().edit_intensity = false
	picker.get_picker().color_modes_visible = false
	picker.get_picker().presets_visible = false
	use_small_text(picker.get_picker())
	picker.get_popup().about_to_popup.connect(_place_beside.bind(picker, sidebar))
	return picker


static func use_small_text(node : Node) -> void:
	for child : Node in node.get_children(true):
		if child is Label:
			child.theme_type_variation = &"SmallLabel"
		elif child is LineEdit and child.get_parent() is SpinBox:
			child.theme_type_variation = &"SmallSpinBoxLineEdit"
		use_small_text(child)


# overridden built-in virtual methods:

func _ready() -> void:
	values.load_saved()
	for value : Dictionary in ThemeValues.VALUES:
		rows_box.add_child(_make_row(value))
	reset_all_button.pressed.connect(_on_reset_all)


# regular methods

func zoom_code(step : int) -> void:
	if step == 0:
		values.reset(ZOOM_ID)
	else:
		var limits : Vector2i = LIMITS[ZOOM_ID]
		values.set_value(ZOOM_ID, clampi(values.current(ZOOM_ID) + step, limits.x, limits.y))
	_show(ZOOM_ID)


# signal firing

func _on_reset(id : String) -> void:
	values.reset(id)
	_show(id)


func _on_reset_all() -> void:
	values.reset_all()
	for id : String in _inputs:
		_show(id)


# private methods

func _make_row(value : Dictionary) -> VBoxContainer:
	var row : VBoxContainer = VBoxContainer.new()
	row.add_to_group(SettingsView.ROW_GROUP)
	var label : Label = Label.new()
	label.text = value.label
	label.theme_type_variation = &"SmallLabel"
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(label)
	var line : HBoxContainer = HBoxContainer.new()
	if value.slot == COLOR_SLOT:
		_inputs[value.id] = _make_color_input(value.id)
	elif value.slot in FONT_SLOTS:
		_inputs[value.id] = _make_font_input(value.id)
	else:
		_inputs[value.id] = _make_number_input(value)
	_inputs[value.id].size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(_inputs[value.id])
	line.add_child(_make_reset_button(value.id))
	row.add_child(line)
	_show(value.id)
	return row


func _make_color_input(id : String) -> ColorPickerButton:
	var picker : ColorPickerButton = make_color_picker(owner)
	picker.color_changed.connect(func(color : Color): values.set_value(id, color))
	return picker


func _make_number_input(value : Dictionary) -> SpinBox:
	var spin_box : SpinBox = SpinBox.new()
	spin_box.min_value = LIMITS[value.slot].x
	spin_box.max_value = LIMITS[value.slot].y
	use_small_text(spin_box)
	spin_box.value_changed.connect(func(number : float): values.set_value(value.id, int(number)))
	return spin_box


func _make_font_input(id : String) -> FontPicker:
	var picker : FontPicker = FontPicker.new()
	picker.font_chosen.connect(func(choice : String): values.set_value(id, choice))
	return picker


func _make_reset_button(id : String) -> Button:
	var button : Button = Button.new()
	button.text = RESET_GLYPH
	button.tooltip_text = "Reset"
	button.theme_type_variation = &"SmallButton"
	button.pressed.connect(_on_reset.bind(id))
	return button


func _show(id : String) -> void:
	var input : Control = _inputs[id]
	if input is ColorPickerButton:
		input.color = values.current(id)
	elif input is FontPicker:
		input.choice = values.current(id)
	else:
		input.set_value_no_signal(values.current(id))


static func _place_beside(picker : ColorPickerButton, sidebar : Control) -> void:
	var popup : PopupPanel = picker.get_popup()
	var bottom_limit : int = int(picker.get_viewport_rect().size.y) - popup.size.y
	popup.position = Vector2i(int(sidebar.get_global_rect().end.x) + POPUP_GAP, mini(int(picker.global_position.y), bottom_limit))
