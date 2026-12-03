class_name FileInfoPanel
extends VBoxContainer

# signals
signal open_changed(open : bool)

# constants
const SETTINGS_PATH : String = "user://layout.cfg"
const FOLDER_GLYPH : String = "\U0F0256"
const CLOCK_GLYPH : String = "\U0F0150"
const LINES_GLYPH : String = "\U0F027B"
const COLUMN_GLYPH : String = "\U0F05E7"
const SELECTION_GLYPH : String = "\U0F0489"
const SIZE_GLYPH : String = "\U0F02CA"
const WORDS_GLYPH : String = "\U0F0B1E"
const WARNING_GLYPH : String = "\U0F0026"
# words are counted once typing pauses, like the boxes re-parse
const WORDS_DELAY_SECONDS : float = 0.08
const MONTHS : Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

# regular variables
var open : bool = false
var _code_edit : CodeEdit
var _path : String = ""
var _icons : Array[Label] = []
var _location : Label
var _modified : Label
var _lines : Label
var _column : Label
var _selection : Label
var _size : Label
var _words : Label
var _words_timer : Timer
# a row shown only with a warning about the file
var _warning : Label

# static methods

# pure: anything between whitespace is a word
static func word_count(text : String) -> int:
	return text.replace("\t", " ").replace("\n", " ").replace("\r", " ").split(" ", false).size()


# pure: "1 word", "1,204 words"
static func words_text(count : int) -> String:
	return "%s word%s" % [grouped(count), "" if count == 1 else "s"]


# 1234567 → "1,234,567"
static func grouped(count : int) -> String:
	var digits : String = str(count)
	var text : String = ""
	for index : int in digits.length():
		if index > 0 and (digits.length() - index) % 3 == 0:
			text += ","
		text += digits[index]
	return text


# the panel's caret lines as text; the info strip shows them too
static func caret_texts(code_edit : CodeEdit) -> Dictionary:
	var selected_text : String = code_edit.get_selected_text()
	var selection : String = "Sel %d" % selected_text.length()
	if not selected_text.is_empty():
		selection += " · " + words_text(word_count(selected_text))
	return {
		"lines": "Ln %d / %d" % [code_edit.get_caret_line() + 1, code_edit.get_line_count()],
		"column": "Col %d" % (code_edit.get_caret_column() + 1),
		"selection": selection,
		"selected": not selected_text.is_empty(),
	}


# an icon + text pair added to `row`; returns the text label
static func add_pair(row : Node, glyph : String, icon_type : String = "InfoIcon", text_type : String = "SmallLabel") -> Label:
	var icon : Label = Label.new()
	icon.text = glyph
	icon.theme_type_variation = icon_type
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var text : Label = Label.new()
	text.theme_type_variation = text_type
	row.add_child(icon)
	row.add_child(text)
	return text


# overridden built-in virtual methods:

func _init() -> void:
	theme_type_variation = &"InfoRows"
	_location = _row(FOLDER_GLYPH)
	_modified = _row(CLOCK_GLYPH)
	_lines = _row(LINES_GLYPH)
	_column = _row(COLUMN_GLYPH)
	_selection = _add_pair(_column.get_parent(), SELECTION_GLYPH, "InfoIcon", "SmallLabel")
	# short and shares its row: no stretch, so the selection stays beside it
	_column.size_flags_horizontal = SIZE_FILL
	_column.clip_text = false
	# a trimming label may shrink to nothing, so the column never trims
	_column.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_size = _row(SIZE_GLYPH, "TinyIcon", "TinyLabel")
	_words = _add_pair(_size.get_parent(), WORDS_GLYPH, "TinyIcon", "TinyLabel")
	# short and shares its row, like the column: the words stay beside it
	_size.size_flags_horizontal = SIZE_FILL
	_size.clip_text = false
	_size.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_words_timer = Timer.new()
	_words_timer.one_shot = true
	_words_timer.wait_time = WORDS_DELAY_SECONDS
	_words_timer.timeout.connect(_show_words)
	add_child(_words_timer)
	_location.mouse_filter = MOUSE_FILTER_PASS
	_warning = _row(WARNING_GLYPH, "WarningIcon", "WarningLabel")
	# a whole sentence: wraps instead of trimming (clipped, a wrapping
	# label asks for no height and shows nothing)
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning.clip_text = false
	_warning.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_warning.get_parent().visible = false


func _ready() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	open = config.get_value("file_info", "open", false)


func _notification(what : int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_align_icons()


# regular methods

func toggle() -> void:
	open = not open
	open_changed.emit(open)
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("file_info", "open", open)
	config.save(SETTINGS_PATH)


func track(code_edit : CodeEdit) -> void:
	if is_instance_valid(_code_edit):
		_code_edit.caret_changed.disconnect(_show_caret)
		_code_edit.text_changed.disconnect(_on_text_changed)
		_code_edit.gui_input.disconnect(_on_code_input)
	_code_edit = code_edit
	if _code_edit:
		_code_edit.caret_changed.connect(_show_caret)
		_code_edit.text_changed.connect(_on_text_changed)
		_code_edit.gui_input.connect(_on_code_input)
		_show_caret()
		_show_words()


# "" hides the row
func set_warning(text : String) -> void:
	_warning.text = text
	_warning.get_parent().visible = not text.is_empty()


func show_file(path : String) -> void:
	_path = path
	var on_disk : bool = path.is_absolute_path() and FileAccess.file_exists(path)
	_location.text = _short_dir(path) if on_disk else "Unsaved"
	_location.tooltip_text = path.get_base_dir() if on_disk else ""
	_modified.get_parent().visible = on_disk
	if on_disk:
		_modified.text = _local_date(FileAccess.get_modified_time(path))
		_size.text = String.humanize_size(FileAccess.get_size(path))
	else:
		_show_buffer_size()


# signal firing

func _on_text_changed() -> void:
	_show_caret()
	_words_timer.start()
	if not _path.is_absolute_path():
		_show_buffer_size()


# deselecting (Esc, click on the caret) doesn't move the caret
func _on_code_input(_event : InputEvent) -> void:
	_show_caret.call_deferred()


# private methods

func _show_caret() -> void:
	var texts : Dictionary = caret_texts(_code_edit)
	_lines.text = texts.lines
	_column.text = texts.column
	_selection.text = texts.selection
	for label : Control in _pair_of(_selection):
		label.visible = texts.selected


func _show_words() -> void:
	if is_instance_valid(_code_edit):
		_words.text = words_text(word_count(_code_edit.text))


func _show_buffer_size() -> void:
	var bytes : int = _code_edit.text.to_utf8_buffer().size() if _code_edit else 0
	_size.text = String.humanize_size(bytes)


func _short_dir(path : String) -> String:
	var home : String = OS.get_environment("HOME")
	var folder : String = path.get_base_dir()
	if not home.is_empty() and folder.begins_with(home):
		return "~" + folder.trim_prefix(home)
	return folder


func _local_date(unix_time : int) -> String:
	var bias : int = Time.get_time_zone_from_system().bias * 60
	var date : Dictionary = Time.get_datetime_dict_from_unix_time(unix_time + bias)
	return "%d %s %d, %02d:%02d" % [date.day, MONTHS[date.month - 1], date.year, date.hour, date.minute]


func _row(glyph : String, icon_type : String = "InfoIcon", text_type : String = "SmallLabel") -> Label:
	var row : HBoxContainer = HBoxContainer.new()
	add_child(row)
	var text : Label = _add_pair(row, glyph, icon_type, text_type)
	# trims with … instead of forcing the sidebar wider than the split
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.clip_text = true
	return text


# a pair whose icon joins the aligned column
func _add_pair(row : Node, glyph : String, icon_type : String, text_type : String) -> Label:
	var text : Label = add_pair(row, glyph, icon_type, text_type)
	_icons.append(_pair_of(text)[1])
	return text


func _pair_of(text : Label) -> Array[Control]:
	return [text, text.get_parent().get_child(text.get_index() - 1)]


# every icon as wide as the widest, so the texts start in one column
func _align_icons() -> void:
	var width : float = 0.0
	for icon : Label in _icons:
		icon.custom_minimum_size.x = 0.0
		width = maxf(width, icon.get_minimum_size().x)
	for icon : Label in _icons:
		icon.custom_minimum_size.x = width
