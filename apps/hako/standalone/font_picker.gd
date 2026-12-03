class_name FontPicker
extends OptionButton

# A font dropdown: Default, Browse… (native file chooser) or any
# installed font. `choice` is "" for Default, a file path or a family.

# signals
signal font_chosen(choice : String)

# constants
const BROWSE : String = "<browse>"

# static variables
# Read once: every picker shows the same list, and asking the OS is slow.
static var _system_fonts : Array[String] = []

# regular variables
var choice : String = "":
	set(value):
		choice = value
		_fill()
var _dialog : FileDialog

# overridden built-in virtual methods:

func _init() -> void:
	fit_to_longest_item = false
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item_selected.connect(_on_item_selected)
	_fill()


# signal firing

func _on_item_selected(index : int) -> void:
	var picked : String = get_item_metadata(index)
	if picked == BROWSE:
		_browse()
		# Keep showing the current font until a file is chosen.
		_fill()
		return
	choice = picked
	font_chosen.emit(picked)


func _on_file_selected(path : String) -> void:
	choice = path
	font_chosen.emit(path)


# private methods

func _browse() -> void:
	if _dialog == null:
		_dialog = FileDialog.new()
		_dialog.title = "Choose a font"
		_dialog.mode_overrides_title = false
		_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_dialog.filters = PackedStringArray(["*.ttf, *.otf, *.woff, *.woff2 ; Fonts"])
		_dialog.use_native_dialog = true
		_dialog.file_selected.connect(_on_file_selected)
		add_child(_dialog)
	_dialog.popup_file_dialog()


func _fill() -> void:
	clear()
	_add("Default", "")
	_add("Browse…", BROWSE)
	if choice.is_absolute_path():
		_add(choice.get_file(), choice)
	add_separator()
	if _system_fonts.is_empty():
		_system_fonts = FontChoice.system_fonts()
	for family : String in _system_fonts:
		_add(family, family)
	for index : int in item_count:
		if get_item_metadata(index) == choice:
			select(index)


func _add(text : String, value : String) -> void:
	add_item(text)
	set_item_metadata(item_count - 1, value)
