class_name PinBar
extends HFlowContainer

# constants
const SETTINGS_PATH : String = "user://toolbar.cfg"
const DEFAULT_PINS : Array[String] = ["indent_style", "auto_indent"]
const PIN_TEXT : String = "Pin to toolbar"
const UNPIN_TEXT : String = "Unpin from toolbar"

# regular variables
@onready var settings_button : Button = %SettingsButton
@onready var pin_menu : PopupMenu = %PinMenu
var _pinnables : Dictionary[String, Pinnable] = {}
var _pins : Array[String] = []
var _buttons : Dictionary[String, Button] = {}
var _menu_target : Pinnable

# overridden built-in virtual methods:

func _ready() -> void:
	pin_menu.id_pressed.connect(func(_id): _toggle_pin(_menu_target))


# signal firing

func _on_glyph_changed(pinnable : Pinnable) -> void:
	if _buttons.has(pinnable.id):
		_buttons[pinnable.id].text = pinnable.glyph


func _on_button_gui_input(event : InputEvent, pinnable : Pinnable) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		show_menu(event.global_position, pinnable)


func _on_pin_drag(_at : Vector2, pinnable : Pinnable) -> Variant:
	var preview : Label = Label.new()
	preview.text = pinnable.glyph
	_buttons[pinnable.id].set_drag_preview(preview)
	return {"pin": pinnable.id}


func _on_pin_can_drop(_at : Vector2, data : Variant) -> bool:
	return data is Dictionary and data.has("pin")


func _on_pin_drop(at : Vector2, data : Variant, target_id : String) -> void:
	var dragged : String = data["pin"]
	if dragged == target_id:
		return
	_pins.erase(dragged)
	var index : int = _pins.find(target_id)
	if at.x > _buttons[target_id].size.x / 2:
		index += 1
	_pins.insert(index, dragged)
	_save()
	_rebuild()


# regular methods

func register(pinnables : Array[Pinnable]) -> void:
	for pinnable : Pinnable in pinnables:
		_pinnables[pinnable.id] = pinnable
		pinnable.glyph_changed.connect(_on_glyph_changed.bind(pinnable))
		pinnable.menu_requested.connect(show_menu.bind(pinnable))
	_load()
	_rebuild()


func show_menu(at : Vector2, pinnable : Pinnable) -> void:
	_menu_target = pinnable
	pin_menu.clear()
	pin_menu.add_item(UNPIN_TEXT if pinnable.id in _pins else PIN_TEXT)
	pin_menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


# private methods

func _load() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	var saved : Array = config.get_value("toolbar", "pins", DEFAULT_PINS)
	_pins.assign(saved.filter(func(pin_id): return _pinnables.has(pin_id)))


func _toggle_pin(pinnable : Pinnable) -> void:
	if pinnable.id in _pins:
		_pins.erase(pinnable.id)
	else:
		_pins.append(pinnable.id)
	_save()
	_rebuild()


func _save() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.set_value("toolbar", "pins", _pins)
	config.save(SETTINGS_PATH)


func _rebuild() -> void:
	for button : Button in _buttons.values():
		remove_child(button)
		button.queue_free()
	_buttons.clear()
	for pin_id : String in _pins:
		_buttons[pin_id] = _make_button(_pinnables[pin_id])
	move_child(settings_button, -1)


func _make_button(pinnable : Pinnable) -> Button:
	var button : Button = Button.new()
	button.text = pinnable.glyph
	button.tooltip_text = pinnable.label
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.theme_type_variation = &"ToolsBarButton"
	button.pressed.connect(pinnable.activate)
	button.gui_input.connect(_on_button_gui_input.bind(pinnable))
	button.set_drag_forwarding(_on_pin_drag.bind(pinnable), _on_pin_can_drop, _on_pin_drop.bind(pinnable.id))
	add_child(button)
	return button
