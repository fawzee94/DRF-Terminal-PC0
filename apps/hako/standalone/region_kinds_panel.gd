class_name RegionKindsPanel
extends VBoxContainer

# signals
signal kinds_changed(extension : String, disabled : Array[String])

# regular variables
@onready var extension_button : OptionButton = %ExtensionButton
var settings : RegionKindSettings
var _checkboxes : Dictionary[String, CheckBox] = {}

# overridden built-in virtual methods:

func _ready() -> void:
	_build_checkboxes()
	extension_button.item_selected.connect(func(_index): _show_extension())
	# each tick becomes the title of its kind's colour block; colour popups open beside the sidebar
	var styles_panel : BoxStylesPanel = BoxStylesPanel.new()
	styles_panel.sidebar = owner
	styles_panel.titles.assign(_checkboxes)
	add_child(styles_panel)


# regular methods

func open(active_path : String, open_paths : Array[String]) -> void:
	extension_button.clear()
	for extension : String in _extensions(open_paths):
		extension_button.add_item(extension)
		if extension == active_path.get_extension():
			extension_button.select(extension_button.item_count - 1)
	_show_extension()


# signal firing

func _on_kind_toggled(_pressed : bool) -> void:
	var extension : String = _current_extension()
	if extension.is_empty():
		return
	var disabled : Array[String] = _unticked_kinds()
	settings.set_disabled(extension, disabled)
	settings.save()
	kinds_changed.emit(extension, disabled)


# private methods

func _build_checkboxes() -> void:
	for kind_name : String in RegionParser.kind_names():
		var checkbox : CheckBox = CheckBox.new()
		checkbox.text = kind_name
		checkbox.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		checkbox.toggled.connect(_on_kind_toggled)
		_checkboxes[kind_name] = checkbox


func _show_extension() -> void:
	var extension : String = _current_extension()
	var disabled : Array[String] = settings.get_disabled(extension)
	for kind_name : String in _checkboxes:
		_checkboxes[kind_name].set_pressed_no_signal(not kind_name in disabled)
		_checkboxes[kind_name].disabled = extension.is_empty()
		# the tick is per extension, the colours below it are for every file
		_checkboxes[kind_name].tooltip_text = _tooltip(kind_name, extension)


func _tooltip(kind_name : String, extension : String) -> String:
	if extension.is_empty():
		return "Open a file to pick which boxes it draws"
	return "Draw %s boxes in .%s files (colours apply to every file)" % [kind_name, extension]


func _extensions(open_paths : Array[String]) -> Array[String]:
	var extensions : Array[String] = settings.extensions()
	for path : String in open_paths:
		var extension : String = path.get_extension()
		if not extension.is_empty() and not extension in extensions:
			extensions.append(extension)
	extensions.sort()
	return extensions


func _current_extension() -> String:
	if extension_button.selected < 0:
		return ""
	return extension_button.get_item_text(extension_button.selected)


func _unticked_kinds() -> Array[String]:
	var names : Array[String] = []
	for kind_name : String in _checkboxes:
		if not _checkboxes[kind_name].button_pressed:
			names.append(kind_name)
	return names
