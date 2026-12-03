class_name FilePicker
extends VBoxContainer

# signals
signal file_picked(path : String)
signal files_picked(paths : Array[String])
signal cancelled
signal folder_picked(path : String)

# constants
const SETTINGS_PATH : String = "user://layout.cfg"

# regular variables
@onready var search_bar : LineEdit = %SearchBar
@onready var file_explorer : FileExplorer = %FileExplorer
@onready var search_results : ItemList = %SearchResults
@onready var file_search : FileSearch = %FileSearch
# pressed: the whole disk ("/") instead of home
@onready var root_button : Button = %RootButton
@onready var hidden_toggle : CheckBox = %HiddenToggle
# the file revealed on open, revealed again after a re-root
var _active_path : String = ""

# static methods

# Home, or "/" when asked for or when there's no home folder.
static func start_dir_for(home : String, slash : bool) -> String:
	if slash or home.is_empty() or not DirAccess.dir_exists_absolute(home):
		return "/"
	return home

# overridden built-in virtual methods:

func _ready() -> void:
	search_bar.text_changed.connect(_on_search_changed)
	search_bar.text_submitted.connect(_on_search_submitted)
	file_explorer.files_activated.connect(func(paths): files_picked.emit(paths))
	file_explorer.folder_activated.connect(func(path): folder_picked.emit(path))
	search_results.item_activated.connect(func(index): file_picked.emit(search_results.get_item_metadata(index)))
	file_search.results_found.connect(_on_results_found)
	visibility_changed.connect(func(): if not visible: file_search.search(""))
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	root_button.set_pressed_no_signal(config.get_value("open_view", "root_slash", false))
	hidden_toggle.set_pressed_no_signal(config.get_value("open_view", "show_hidden", false))
	_show_root_button()
	root_button.toggled.connect(_on_option_toggled)
	hidden_toggle.toggled.connect(_on_option_toggled)


func _input(event : InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()


# signal firing

func _on_search_changed(query : String) -> void:
	search_results.clear()
	search_results.visible = not query.is_empty()
	file_explorer.visible = query.is_empty()
	file_search.search(query)


func _on_search_submitted(_text : String) -> void:
	if search_results.visible and search_results.item_count > 0:
		file_picked.emit(search_results.get_item_metadata(0))


func _on_results_found(paths : PackedStringArray) -> void:
	var home : String = OS.get_environment("HOME")
	for path : String in paths:
		var folder : String = path.get_base_dir().replace(home, "~")
		var index : int = search_results.add_item(TreeRow.FILE_GLYPH + " " + path.get_file() + "  " + folder)
		search_results.set_item_metadata(index, path)
		search_results.set_item_tooltip(index, path)


# Either option: remembered, and the listing starts over from the root.
func _on_option_toggled(_pressed : bool) -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("open_view", "root_slash", root_button.button_pressed)
	config.set_value("open_view", "show_hidden", hidden_toggle.button_pressed)
	config.save(SETTINGS_PATH)
	_show_root_button()
	_list()


# regular methods

# to_pick_folder: only folders listed, no search; a folder is picked
func open(active_path : String, to_pick_folder : bool = false) -> void:
	_active_path = active_path
	file_explorer.folders_only = to_pick_folder
	search_bar.visible = not to_pick_folder
	search_bar.clear()
	_on_search_changed("")
	_list()
	if to_pick_folder:
		file_explorer.focus()
	else:
		search_bar.grab_focus()


func start_dir() -> String:
	return start_dir_for(OS.get_environment("HOME"), root_button.button_pressed)


# private methods

func _list() -> void:
	file_explorer.show_hidden = hidden_toggle.button_pressed
	file_explorer.set_root(start_dir())
	file_explorer.reveal(_active_path)


func _show_root_button() -> void:
	root_button.text = "/" if root_button.button_pressed else "~"
	root_button.tooltip_text = "Show home" if root_button.button_pressed else "Show the whole disk"
