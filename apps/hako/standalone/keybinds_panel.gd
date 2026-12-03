class_name KeybindsPanel
extends VBoxContainer

# constants
const PROMPT : String = "Press a key…"
const MODIFIER_KEYS : Array[Key] = [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]

# regular variables
var settings : KeybindSettings = KeybindSettings.new()
var _key_buttons : Dictionary[String, Button] = {}
var _notes : Dictionary[String, Label] = {}
var _listening : String = ""

# overridden built-in virtual methods:

func _ready() -> void:
	settings.load()
	for action : String in KeybindSettings.ACTIONS:
		add_child(_make_row(action))


func _input(event : InputEvent) -> void:
	if _listening.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	if event.keycode in MODIFIER_KEYS:
		return

	var action : String = _listening
	_stop_listening()
	if event.keycode == KEY_ESCAPE:
		return
	_try_bind(action, event)


# signal firing

func _on_key_button_pressed(action : String) -> void:
	_stop_listening()
	_listening = action
	_notes[action].visible = false
	_key_buttons[action].text = PROMPT


func _on_reset(action : String) -> void:
	_stop_listening()
	settings.reset(action)
	_show(action)


# private methods

func _try_bind(action : String, event : InputEventKey) -> void:
	var code : int = KeybindSettings.code_of(event)
	var user : String = settings.user_of(code, action)
	if not user.is_empty():
		_notes[action].text = "%s is used by %s" % [event.as_text(), user]
		_notes[action].visible = true
		return
	settings.bind(action, code)
	_show(action)


func _stop_listening() -> void:
	if not _listening.is_empty():
		_show(_listening)
	_listening = ""


func _show(action : String) -> void:
	_key_buttons[action].text = settings.keys_text(action)


func _make_row(action : String) -> VBoxContainer:
	var row : VBoxContainer = VBoxContainer.new()
	row.add_to_group(SettingsView.ROW_GROUP)
	row.add_child(_make_label(KeybindSettings.ACTIONS[action], &"SmallLabel"))
	var line : HBoxContainer = HBoxContainer.new()
	line.add_child(_make_key_button(action))
	line.add_child(_make_reset_button(action))
	row.add_child(line)
	_notes[action] = _make_label("", &"DimLabel")
	_notes[action].visible = false
	row.add_child(_notes[action])
	return row


func _make_label(text : String, variation : StringName) -> Label:
	var label : Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _make_key_button(action : String) -> Button:
	var button : Button = Button.new()
	button.theme_type_variation = &"KeyButton"
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(_on_key_button_pressed.bind(action))
	button.focus_exited.connect(_on_key_button_left.bind(action))
	_key_buttons[action] = button
	_show(action)
	return button


func _on_key_button_left(action : String) -> void:
	_notes[action].visible = false
	if _listening == action:
		_stop_listening()


func _make_reset_button(action : String) -> Button:
	var button : Button = Button.new()
	button.text = ThemePanel.RESET_GLYPH
	button.tooltip_text = "Reset"
	button.theme_type_variation = &"SmallButton"
	button.pressed.connect(_on_reset.bind(action))
	return button
