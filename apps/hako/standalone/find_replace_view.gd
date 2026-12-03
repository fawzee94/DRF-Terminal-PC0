class_name FindReplaceView
extends VBoxContainer

# signals
signal cancelled

# regular variables
var finder : FindReplace = FindReplace.new()
var target : CodeEdit:
	set(value):
		if is_instance_valid(target):
			target.set_search_text("")
			target.queue_redraw()
			target.caret_changed.disconnect(_update_count)
			target.text_changed.disconnect(_update_count)
		target = value
		finder.code_edit = value
		if target:
			target.caret_changed.connect(_update_count)
			target.text_changed.connect(_update_count)
		_highlight()
@onready var find_field : LineEdit = %FindField
@onready var replace_field : LineEdit = %ReplaceField
@onready var previous_button : Button = %PreviousButton
@onready var next_button : Button = %NextButton
@onready var match_count_label : Label = %MatchCountLabel
@onready var match_case_box : CheckBox = %MatchCaseBox
@onready var whole_word_box : CheckBox = %WholeWordBox
@onready var replace_button : Button = %ReplaceButton
@onready var replace_all_button : Button = %ReplaceAllButton

# overridden built-in virtual methods:

func _ready() -> void:
	find_field.text_changed.connect(func(_text): _highlight())
	find_field.text_submitted.connect(func(_text): _find(Input.is_key_pressed(KEY_SHIFT)))
	replace_field.text_submitted.connect(func(_text): _replace())
	previous_button.pressed.connect(_find.bind(true))
	next_button.pressed.connect(_find.bind(false))
	match_case_box.toggled.connect(func(_on): _highlight())
	whole_word_box.toggled.connect(func(_on): _highlight())
	replace_button.pressed.connect(_replace)
	replace_all_button.pressed.connect(func(): finder.replace_all(find_field.text, replace_field.text, _flags()))
	visibility_changed.connect(_on_visibility_changed)


func _input(event : InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()


# signal firing

func _on_visibility_changed() -> void:
	_highlight()
	if visible:
		focus()
	elif is_instance_valid(target):
		target.grab_focus()


# regular methods

func focus() -> void:
	find_field.grab_focus()
	find_field.select_all()


# private methods

func _find(backwards : bool) -> void:
	finder.find_next(find_field.text, _flags(), backwards)


func _replace() -> void:
	finder.replace(find_field.text, replace_field.text, _flags())


func _flags() -> int:
	var flags : int = 0
	if match_case_box.button_pressed:
		flags |= TextEdit.SEARCH_MATCH_CASE
	if whole_word_box.button_pressed:
		flags |= TextEdit.SEARCH_WHOLE_WORDS
	return flags


func _highlight() -> void:
	if not is_instance_valid(target) or not is_node_ready():
		return
	target.set_search_flags(_flags())
	target.set_search_text(find_field.text if visible else "")
	target.queue_redraw()
	_update_count()


func _update_count() -> void:
	if not visible or not is_node_ready():
		return
	var position : Vector2i = finder.match_position(find_field.text, _flags())
	if find_field.text.is_empty():
		match_count_label.text = ""
	elif position.x == 0 and position.y > 0:
		match_count_label.text = "– / %d" % position.y
	else:
		match_count_label.text = "%d / %d" % [position.x, position.y]
