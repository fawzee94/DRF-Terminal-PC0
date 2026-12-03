class_name ProjectBar
extends HFlowContainer

# One button per project, showing its name.
# Click switches, middle-click closes, double-click renames,
# right-click opens a menu with Rename and Close project (a folder
# project also gets its two ticks and the hidden extensions).

# signals
signal project_selected(index : int)
signal project_close_requested(index : int)
signal project_rename_requested(index : int, new_name : String)
signal project_option_changed(index : int, key : String, value : Variant)
signal hidden_extensions_requested(index : int)

# constants
const UNTITLED : String = "Untitled"
const MAX_WIDTH : float = 120.0
const RENAME_ID : int = 0
const CLOSE_ID : int = 1
const SHOW_HIDDEN_ID : int = 2
const HIDE_EXTENSIONS_ID : int = 3
const EXTENSIONS_ID : int = 4
# menu id → the project option its tick flips
const OPTION_KEYS : Dictionary = {SHOW_HIDDEN_ID: "show_hidden", HIDE_EXTENSIONS_ID: "hide_extensions"}

# regular variables
var _projects : Array = []
var _current : int = 0
var _menu : PopupMenu = PopupMenu.new()
var _menu_index : int = 0

# overridden built-in virtual methods:

func _ready() -> void:
	_menu.id_pressed.connect(_on_menu_id_pressed)
	# Internal: get_children() skips it, so _rebuild() leaves it alone.
	add_child(_menu, false, INTERNAL_MODE_FRONT)

# regular methods

# Only a new list of names rebuilds the buttons. A plain switch just moves
# the highlight: the clicked button survives its click (and squishes).
func show_projects(projects : Array, current : int) -> void:
	var same_names : bool = _names(projects) == _names(_projects)
	_projects = projects
	_current = current
	# one button per project: no rename field among them (indexes off), not empty
	if same_names and not projects.is_empty() and get_child_count() == projects.size():
		get_child(current).button_pressed = true
	else:
		_rebuild()


# signal firing

func _on_button_gui_input(event : InputEvent, index : int) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return

	if event.button_index == MOUSE_BUTTON_MIDDLE:
		project_close_requested.emit(index)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_fill_menu(index)
		_menu.popup(Rect2i(Vector2i(event.global_position), Vector2i.ZERO))
	elif event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		_start_rename(index)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		project_selected.emit(index)


func _on_menu_id_pressed(id : int) -> void:
	if id == RENAME_ID:
		# Deferred: let the menu close before the field takes focus.
		_start_rename.call_deferred(_menu_index)
	elif id == CLOSE_ID:
		project_close_requested.emit(_menu_index)
	elif id in OPTION_KEYS:
		var key : String = OPTION_KEYS[id]
		project_option_changed.emit(_menu_index, key, not _projects[_menu_index].get(key, false))
	elif id == EXTENSIONS_ID:
		hidden_extensions_requested.emit(_menu_index)


func _on_rename_gui_input(event : InputEvent, field : LineEdit) -> void:
	if event.is_action_pressed("ui_cancel"):
		field.accept_event()
		field.release_focus()


# private methods

# Built for the clicked project, so the ticks show its own settings.
func _fill_menu(index : int) -> void:
	_menu_index = index
	_menu.clear()
	_menu.add_item("Rename", RENAME_ID)
	_menu.add_item("Close project", CLOSE_ID)
	var project : Dictionary = _projects[index]
	if not ProjectList.is_folder(project):
		return
	_menu.add_separator()
	_menu.add_check_item("Show hidden files", SHOW_HIDDEN_ID)
	_menu.set_item_checked(_menu.get_item_index(SHOW_HIDDEN_ID), project.show_hidden)
	_menu.add_check_item("Hide extensions", HIDE_EXTENSIONS_ID)
	_menu.set_item_checked(_menu.get_item_index(HIDE_EXTENSIONS_ID), project.hide_extensions)
	_menu.add_item("Hidden extensions…", EXTENSIONS_ID)


func _rebuild() -> void:
	for child : Node in get_children():
		remove_child(child)
		child.queue_free()

	# one pressed at a time; clicking the pressed one keeps it pressed
	var group : ButtonGroup = ButtonGroup.new()
	for index : int in _projects.size():
		var button : Button = _make_button(index)
		button.button_group = group
		add_child(button)
		# Measured once in the tree, so our theme's font is used.
		# Natural width up to MAX_WIDTH, then the text is cut with "…".
		button.custom_minimum_size.x = min(button.get_combined_minimum_size().x, MAX_WIDTH)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _make_button(index : int) -> Button:
	var project_name : String = _projects[index].name
	var button : Button = Button.new()
	button.theme_type_variation = &"ProjectButton" if project_name else &"UntitledProjectButton"
	button.text = project_name if project_name else UNTITLED
	button.tooltip_text = project_name
	# a folder project: a folder glyph before the name, its folder as the tooltip
	if ProjectList.is_folder(_projects[index]):
		button.text = TreeRow.FOLDER_GLYPH + " " + project_name
		button.tooltip_text = _projects[index].root
	button.toggle_mode = true
	button.button_pressed = (index == _current)
	button.gui_input.connect(_on_button_gui_input.bind(index))
	return button


# Swaps the button for a text field; Enter renames, Esc or clicking away cancels.
func _start_rename(index : int) -> void:
	var button : Button = get_child(index)
	var field : LineEdit = LineEdit.new()
	field.text = _projects[index].name
	field.placeholder_text = UNTITLED
	field.theme_type_variation = &"ProjectNameEdit"
	# Same width as the button it replaces.
	field.custom_minimum_size.x = button.size.x
	field.text_submitted.connect(func(new_name : String): project_rename_requested.emit(index, new_name))
	field.gui_input.connect(_on_rename_gui_input.bind(field))
	# Deferred: the field may be removed while it loses focus.
	field.focus_exited.connect(_rebuild, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(field)
	move_child(field, index)
	button.hide()
	field.grab_focus()
	field.select_all()


static func _names(projects : Array) -> Array:
	return projects.map(func(project : Dictionary) -> String: return project.name)
