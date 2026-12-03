class_name Pinnable
extends Node

# signals
signal glyph_changed
signal menu_requested(at : Vector2)
signal page_requested(page : Control)

# exported variables
@export var id : String
@export var glyph : String:
	set(value):
		glyph = value
		if is_node_ready():
			_show()
		glyph_changed.emit()
@export var label : String
# the glyph alone, the label as a tooltip (the Settings tools row)
@export var icon_only : bool = false

# static methods

# the Pinnable child of a node, or null
static func of(node : Node) -> Pinnable:
	if not node:
		return null
	for child : Node in node.get_children():
		if child is Pinnable:
			return child
	return null


# overridden built-in virtual methods:

func _ready() -> void:
	listen_to(get_parent())
	_show()


# signal firing

func _on_parent_gui_input(event : InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		menu_requested.emit(event.global_position)


# regular methods

# a right click on this control opens the pin menu
func listen_to(control : Control) -> void:
	control.gui_input.connect(_on_parent_gui_input)


# a button is pressed; anything else is a Settings page to open
func activate() -> void:
	var parent : Node = get_parent()
	if not parent is BaseButton:
		page_requested.emit(parent)
	elif parent.toggle_mode:
		parent.button_pressed = not parent.button_pressed
	else:
		parent.pressed.emit()


# private methods

func _show() -> void:
	var parent : Node = get_parent()
	if parent is BaseButton and icon_only:
		parent.text = glyph
		parent.tooltip_text = label
	elif parent is BaseButton:
		parent.text = "%s %s" % [glyph, label]
