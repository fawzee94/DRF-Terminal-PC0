class_name InfoStrip
extends HBoxContainer

# The file name and caret info on one line, styled like the sidebar's
# header and info panel: shown beside the collapsed toolbar, where the
# sidebar can't be seen. Follows the tracked CodeEdit's caret live. The
# details (Ln, Col, words, Sel) start hidden; clicking the name shows / hides
# them (saved). Shown, the groups spread over the whole row.

# constants
const FILE_LABEL_SCENE : PackedScene = preload("res://standalone/current_file_label.tscn")
const FADE_SECONDS : float = 0.15
const SETTINGS_PATH : String = "user://layout.cfg"

# regular variables
var _file_label : CurrentFileLabel
var _lines : Label
var _column : Label
var _words : Label
var _selection : Label
# Ln / Col / Sel and the spacers spreading them, toggled together
var _details : HBoxContainer
# whether the details are shown (or on their way in)
var _open : bool = false
var _code_edit : CodeEdit
var _fade : Tween
var _details_fade : Tween
# words are counted once typing pauses, like the info panel
var _words_timer : Timer

# overridden built-in virtual methods:

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_file_label = FILE_LABEL_SCENE.instantiate()
	# centred on the row (the header bottom-aligns it)
	_file_label.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(_file_label)
	_details = HBoxContainer.new()
	_details.size_flags_horizontal = SIZE_EXPAND_FILL
	_details.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_details)
	_lines = _add_group(FileInfoPanel.LINES_GLYPH)
	_column = _add_group(FileInfoPanel.COLUMN_GLYPH)
	_words = _add_group(FileInfoPanel.WORDS_GLYPH)
	_selection = _add_group(FileInfoPanel.SELECTION_GLYPH)
	_words_timer = Timer.new()
	_words_timer.one_shot = true
	_words_timer.wait_time = FileInfoPanel.WORDS_DELAY_SECONDS
	_words_timer.timeout.connect(_show_words)
	add_child(_words_timer)


# the name takes its full width: a trimming label in a slot that doesn't
# stretch shrinks to nothing
func _ready() -> void:
	_file_label.name_label.size_flags_horizontal = SIZE_FILL
	_file_label.name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	# smaller than the header's, to sit in the toolbar's row
	_file_label.name_label.theme_type_variation = &"InfoStripName"
	# clickable text, like the header's name: lifts, squishes, toggles
	PointerFeel.attach_text(_file_label)
	_file_label.clicked.connect(_on_name_clicked)
	_open = _load_open()
	_details.visible = _open


# signal firing

func _on_name_clicked() -> void:
	PointerFeel.squish(_file_label)
	set_details_open(not _open)

# deselecting (Esc, click on the caret) doesn't move the caret
func _on_code_input(_event : InputEvent) -> void:
	_show_caret.call_deferred()


# regular methods

func show_file(path : String, code_edit : CodeEdit) -> void:
	_file_label.show_path(path)
	_track(code_edit)


# "" hides the mark after the name
func set_warning(text : String) -> void:
	_file_label.set_warning(text)


func set_unsaved(unsaved : bool) -> void:
	_file_label.set_unsaved(unsaved, get_theme_color("unsaved", "Documents"))


# fades in / out; hidden once faded out
func fade(shown : bool) -> void:
	_fade = _fade_control(self, shown, _fade)


func details_open() -> bool:
	return _open


func set_details_open(open : bool) -> void:
	_open = open
	_details_fade = _fade_control(_details, open, _details_fade)
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("info_strip", "open", open)
	config.save(SETTINGS_PATH)


# private methods

# the strip fade (standards: a floating strip appearing / leaving)
func _fade_control(control : Control, shown : bool, running : Tween) -> Tween:
	if running:
		running.kill()
	if shown and not control.visible:
		control.modulate.a = 0.0
		control.visible = true
	var tween : Tween = create_tween()
	tween.tween_property(control, "modulate:a", 1.0 if shown else 0.0, FADE_SECONDS)
	if not shown:
		tween.tween_callback(control.hide)
	return tween


func _load_open() -> bool:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	return config.get_value("info_strip", "open", false)

func _track(code_edit : CodeEdit) -> void:
	if is_instance_valid(_code_edit):
		_code_edit.caret_changed.disconnect(_show_caret)
		_code_edit.text_changed.disconnect(_show_caret)
		_code_edit.text_changed.disconnect(_words_timer.start)
		_code_edit.gui_input.disconnect(_on_code_input)
	_code_edit = code_edit
	for label : Control in [_lines, _column, _words, _selection]:
		_pair_visible(label, code_edit != null)
	if not _code_edit:
		return
	_code_edit.caret_changed.connect(_show_caret)
	_code_edit.text_changed.connect(_show_caret)
	_code_edit.text_changed.connect(_words_timer.start)
	_code_edit.gui_input.connect(_on_code_input)
	_show_caret()
	_show_words()


func _show_caret() -> void:
	if not is_instance_valid(_code_edit):
		return
	var texts : Dictionary = FileInfoPanel.caret_texts(_code_edit)
	_lines.text = texts.lines
	_column.text = texts.column
	_selection.text = texts.selection
	_pair_visible(_selection, texts.selected)


func _show_words() -> void:
	if is_instance_valid(_code_edit):
		_words.text = FileInfoPanel.words_text(FileInfoPanel.word_count(_code_edit.text))


# a spacer, then an icon + text pair in its own box: the spacers share the
# free width, so the groups spread over the row and re-space by themselves
func _add_group(glyph : String) -> Label:
	var spacer : Control = Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	_details.add_child(spacer)
	var group : HBoxContainer = HBoxContainer.new()
	_details.add_child(group)
	# tiny, like the panel's size row: the name stays the eye-catcher
	return FileInfoPanel.add_pair(group, glyph, "TinyIcon", "TinyLabel")


# hides the pair's group and the spacer before it
func _pair_visible(text : Label, shown : bool) -> void:
	var group : Control = text.get_parent()
	group.visible = shown
	_details.get_child(group.get_index() - 1).visible = shown
