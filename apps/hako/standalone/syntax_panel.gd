class_name SyntaxPanel
extends VBoxContainer

# Settings > Syntax: one foldable section per language (a list of
# extensions), with comments, quotes and named keyword groups. Every
# edit is saved and announced with `changed` so open documents update
# live.

# signals
signal changed

# constants
const ADD_GLYPH : String = "\uf067"
const DELETE_GLYPH : String = "\uf1f8"
const OPEN_GLYPH : String = "\uf078"
const FOLDED_GLYPH : String = "\uf054"
const SWATCH_WIDTH : float = 24.0
# Rows under Strings: label, on/off key, colour key, what it matches.
const KINDS : Array = [
	["Numbers", "numbers", "number_color", "Digits, e.g. 42 or 0.5"],
	["Symbols", "symbols", "symbol_color", "Punctuation, e.g. ( ) + = ,"],
	["Functions", "functions", "function_color", "A word right before (, e.g. print("],
	["Members", "members", "member_color", "A word right after ., e.g. .size"],
	]

# regular variables
var settings : SyntaxSettings:
	set(value):
		settings = value
		_blocks = settings.blocks()
		# Start folded so the list stays short.
		_open.clear()
		_open.resize(_blocks.size())
		_open.fill(false)
		_rebuild()
# Our own copy of the settings' blocks (blocks() hands out a copy).
var _blocks : Array = []
# Which languages are unfolded, by index; kept across rebuilds.
var _open : Array = []
var _extension_fields : Array[LineEdit] = []
var _extension_notes : Array[Label] = []
# Per language: one keyword box / note per group.
var _keyword_boxes : Array = []
var _keyword_notes : Array = []
# Per language: its header strip, fold button and the Reveal holding its body.
var _strips : Array[PanelContainer] = []
var _fold_buttons : Array[Button] = []
var _reveals : Array[Reveal] = []

# signal firing

func _on_extensions_changed(text : String, index : int) -> void:
	_blocks[index].extensions = _parse_extensions(text)
	_commit()


func _on_block_value_changed(value : Variant, index : int, key : String) -> void:
	_blocks[index][key] = value
	_commit()


func _on_group_value_changed(value : Variant, index : int, group : int, key : String) -> void:
	_blocks[index].groups[group][key] = value
	_commit()


func _on_group_color_changed(color : Color, index : int, group : int) -> void:
	_keyword_boxes[index][group].add_theme_color_override("font_color", color)
	_on_group_value_changed(color, index, group, "color")


# Slides the body instead of rebuilding the panel; the body is built the
# first time it opens.
func _on_fold_toggled(index : int) -> void:
	_open[index] = not _open[index]
	PointerFeel.squish(_strips[index])
	_fold_buttons[index].text = OPEN_GLYPH if _open[index] else FOLDED_GLYPH
	var reveal : Reveal = _reveals[index]
	if _open[index] and reveal.get_child_count() == 0:
		reveal.add_child(_make_body(index))
		_show_clashes()
	reveal.slide(_open[index])


func _on_add_language() -> void:
	_blocks.append(SyntaxSettings.defaults()[0].merged({"extensions": [], "line_comment": "", "groups": []}, true))
	_open.append(true)
	_save()
	_rebuild()
	_extension_fields.back().grab_focus()


func _on_delete_language(index : int) -> void:
	_blocks.remove_at(index)
	_open.remove_at(index)
	_save()
	_rebuild()


func _on_add_group(index : int) -> void:
	_blocks[index].groups.append({"name": "", "keywords": [], "color": ThemeDB.get_project_theme().get_color("keyword", "Syntax")})
	_save()
	_rebuild()


func _on_delete_group(index : int, group : int) -> void:
	_blocks[index].groups.remove_at(group)
	_save()
	_rebuild()


func _on_reset() -> void:
	settings.reset()
	# Re-assigning runs the setter: re-reads the blocks and rebuilds.
	settings = settings
	changed.emit()


# private methods

# For edits inside a language: the fields stay, only the warnings update.
func _commit() -> void:
	_save()
	_show_clashes()


func _save() -> void:
	settings.set_blocks(_blocks)
	changed.emit()


func _rebuild() -> void:
	for child : Node in get_children():
		remove_child(child)
		child.queue_free()
	_extension_fields.clear()
	_extension_notes.clear()
	_keyword_boxes.clear()
	_keyword_notes.clear()
	_strips.clear()
	_fold_buttons.clear()
	_reveals.clear()

	for index : int in _blocks.size():
		add_child(_make_language(index))
	add_child(_make_footer())
	_show_clashes()


# A clashing field gets the Peach warning look, with a dim note under it.
func _show_clashes() -> void:
	for index : int in _blocks.size():
		var clashes : Dictionary = SyntaxSettings.clashes_in(_blocks, index)
		var lines : PackedStringArray = []
		for extension : String in clashes:
			lines.append("\"%s\" is already used by %s" % [extension, _title_of(clashes[extension])])
		_warn(_extension_fields[index], _extension_notes[index], &"WarningLineEdit", &"LanguageNameEdit", lines)

		# A folded language has no keyword boxes to mark.
		for group : int in _keyword_boxes[index].size():
			var taken : Dictionary = SyntaxSettings.keyword_clashes_in(_blocks[index], group)
			lines = []
			for keyword : String in taken:
				lines.append("\"%s\" is already in %s" % [keyword, _group_title(index, taken[keyword])])
			for keyword : String in SyntaxSettings.unmatchable_keywords(_blocks[index].groups[group].keywords):
				lines.append("\"%s\" never matches: letters, digits and _ only" % keyword)
			_warn(_keyword_boxes[index][group], _keyword_notes[index][group], &"WarningTextEdit", &"", lines)


func _warn(field : Control, note : Label, warning : StringName, normal : StringName, lines : PackedStringArray) -> void:
	field.theme_type_variation = warning if lines else normal
	note.text = "\n".join(lines)
	note.visible = not lines.is_empty()


#   ▾ gd, sh                       🗑
#     Font      [Default        ▾]
#     Comments  [# ] [/*] [*/]     ■
#     Strings   [x] "  [x] '       ■
#     Numbers   [x]                ■   (and Symbols, Functions, Members)
#     ■ Control flow               🗑
#       if, else, while…
#     + Add group
func _make_language(index : int) -> VBoxContainer:
	var block : Dictionary = _blocks[index]
	var language : VBoxContainer = VBoxContainer.new()

	# A lighter strip than the Settings category headers, bold extensions.
	var strip : PanelContainer = PanelContainer.new()
	strip.theme_type_variation = &"LanguageHeader"
	_strips.append(strip)
	var header : HBoxContainer = HBoxContainer.new()
	strip.add_child(header)
	_fold_buttons.append(_make_small_button(OPEN_GLYPH if _open[index] else FOLDED_GLYPH, "Show / hide", _on_fold_toggled.bind(index)))
	# the whole strip squishes instead (_on_fold_toggled)
	_fold_buttons.back().set_meta(&"no_squish", true)
	header.add_child(_fold_buttons.back())
	var extensions : LineEdit = _make_field(", ".join(block.extensions), "Extensions, e.g. sh, bashrc; . = no extension")
	extensions.theme_type_variation = &"LanguageNameEdit"
	extensions.size_flags_horizontal = SIZE_EXPAND_FILL
	extensions.text_changed.connect(_on_extensions_changed.bind(index))
	_extension_fields.append(extensions)
	header.add_child(extensions)
	header.add_child(_make_small_button(DELETE_GLYPH, "Delete language", _on_delete_language.bind(index)))
	language.add_child(strip)
	_extension_notes.append(_make_note())
	language.add_child(_extension_notes.back())

	_keyword_boxes.append([])
	_keyword_notes.append([])
	var reveal : Reveal = Reveal.new()
	language.add_child(reveal)
	_reveals.append(reveal)
	if _open[index]:
		reveal.add_child(_make_body(index))
	reveal.set_open_now(_open[index])
	return language


# Built on first open: a folded language costs no rows.
func _make_body(index : int) -> VBoxContainer:
	var block : Dictionary = _blocks[index]
	var body : VBoxContainer = VBoxContainer.new()
	body.add_child(_make_font_row(index))
	body.add_child(_make_comments_row(index))
	body.add_child(_make_strings_row(index))
	for kind : Array in KINDS:
		body.add_child(_make_kind_row(index, kind[0], kind[1], kind[2], kind[3]))
	for group : int in block.groups.size():
		body.add_child(_make_group(index, group))
	body.add_child(_make_outline_button(ADD_GLYPH + " Add group", "Add a group of keywords with its own colour", _on_add_group.bind(index)))
	return body


func _make_font_row(index : int) -> HBoxContainer:
	var picker : FontPicker = FontPicker.new()
	picker.choice = _blocks[index].font
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.tooltip_text = "Font for this language; Default is the Theme code font"
	picker.font_chosen.connect(_on_block_value_changed.bind(index, "font"))
	return _make_row("Font", [picker])


func _make_comments_row(index : int) -> HBoxContainer:
	var block : Dictionary = _blocks[index]
	var line_comment : LineEdit = _make_field(block.line_comment, "#")
	line_comment.tooltip_text = "Line comment"
	line_comment.text_changed.connect(_on_block_value_changed.bind(index, "line_comment"))
	var block_start : LineEdit = _make_field(block.block_comment_start, "/*")
	block_start.tooltip_text = "Block comment start"
	block_start.text_changed.connect(_on_block_value_changed.bind(index, "block_comment_start"))
	var block_end : LineEdit = _make_field(block.block_comment_end, "*/")
	block_end.tooltip_text = "Block comment end"
	block_end.text_changed.connect(_on_block_value_changed.bind(index, "block_comment_end"))
	for marker : LineEdit in [line_comment, block_start, block_end]:
		marker.theme_type_variation = &"ShortLineEdit"
	var color : ColorPickerButton = _make_swatch(block.comment_color)
	color.color_changed.connect(_on_block_value_changed.bind(index, "comment_color"))
	return _make_row("Comments", [line_comment, block_start, block_end, color])


func _make_strings_row(index : int) -> HBoxContainer:
	var block : Dictionary = _blocks[index]
	var double_quotes : CheckBox = _make_check("\"", block.double_quotes)
	double_quotes.toggled.connect(_on_block_value_changed.bind(index, "double_quotes"))
	var single_quotes : CheckBox = _make_check("'", block.single_quotes)
	single_quotes.toggled.connect(_on_block_value_changed.bind(index, "single_quotes"))
	var color : ColorPickerButton = _make_swatch(block.string_color)
	color.color_changed.connect(_on_block_value_changed.bind(index, "string_color"))
	return _make_row("Strings", [double_quotes, single_quotes, color])


func _make_kind_row(index : int, text : String, key : String, color_key : String, tooltip : String) -> HBoxContainer:
	var check : CheckBox = _make_check("", _blocks[index][key])
	check.toggled.connect(_on_block_value_changed.bind(index, key))
	var color : ColorPickerButton = _make_swatch(_blocks[index][color_key])
	color.color_changed.connect(_on_block_value_changed.bind(index, color_key))
	var row : HBoxContainer = _make_row(text, [check, color])
	row.tooltip_text = tooltip
	# Children ignore the mouse or pass it on, so hovering anywhere on
	# the row shows the tooltip.
	row.mouse_filter = MOUSE_FILTER_PASS
	return row


# Swatch, name and delete on one line; the keywords wrap below, drawn in
# the group's colour as a preview.
func _make_group(index : int, group : int) -> VBoxContainer:
	var data : Dictionary = _blocks[index].groups[group]
	var box : VBoxContainer = VBoxContainer.new()

	var top : HBoxContainer = HBoxContainer.new()
	var color : ColorPickerButton = _make_swatch(data.color)
	color.color_changed.connect(_on_group_color_changed.bind(index, group))
	top.add_child(color)
	var group_name : LineEdit = _make_field(data.name, "Group name")
	group_name.theme_type_variation = &"FlatLineEdit"
	group_name.size_flags_horizontal = SIZE_EXPAND_FILL
	group_name.text_changed.connect(_on_group_value_changed.bind(index, group, "name"))
	top.add_child(group_name)
	top.add_child(_make_small_button(DELETE_GLYPH, "Delete group", _on_delete_group.bind(index, group)))
	box.add_child(top)

	var keywords : TextEdit = TextEdit.new()
	keywords.text = ", ".join(data.keywords)
	keywords.placeholder_text = "if, else, while"
	keywords.tooltip_text = "Comma-separated words: letters, digits and _ only"
	keywords.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	# Grows with its text instead of scrolling.
	keywords.scroll_fit_content_height = true
	# The one colour set in code: it comes from the user's data, not the theme.
	keywords.add_theme_color_override("font_color", data.color)
	keywords.text_changed.connect(func(): _on_group_value_changed(_split(keywords.text.replace("\n", ",")), index, group, "keywords"))
	_keyword_boxes[index].append(keywords)
	box.add_child(keywords)
	_keyword_notes[index].append(_make_note())
	box.add_child(_keyword_notes[index].back())
	return box


# "+ Add language" centred, then a small "Reset to defaults" bottom right.
func _make_footer() -> VBoxContainer:
	var footer : VBoxContainer = VBoxContainer.new()
	footer.add_child(_make_outline_button(ADD_GLYPH + " Add language", "Add highlighting for more extensions", _on_add_language))
	var reset : Button = _make_small_button(ThemePanel.RESET_GLYPH + " Reset to defaults", "Bring back the gd, json / nix and C-like languages", _on_reset)
	reset.theme_type_variation = &"TinyButton"
	reset.size_flags_horizontal = SIZE_SHRINK_END
	footer.add_child(reset)
	return footer


# A label taking the free space, then the inputs at their own width.
func _make_row(text : String, inputs : Array) -> HBoxContainer:
	var row : HBoxContainer = HBoxContainer.new()
	var label : Label = _make_label(text, &"SmallLabel")
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	for input : Control in inputs:
		row.add_child(input)
	return row


func _make_label(text : String, variation : StringName) -> Label:
	var label : Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _make_note() -> Label:
	var note : Label = _make_label("", &"DimLabel")
	note.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.visible = false
	return note


func _make_field(text : String, placeholder : String) -> LineEdit:
	var field : LineEdit = LineEdit.new()
	field.text = text
	field.placeholder_text = placeholder
	return field


func _make_check(text : String, pressed : bool) -> CheckBox:
	var check : CheckBox = CheckBox.new()
	check.text = text
	check.button_pressed = pressed
	return check


func _make_swatch(color : Color) -> ColorPickerButton:
	var picker : ColorPickerButton = ThemePanel.make_color_picker(owner)
	picker.color = color
	picker.custom_minimum_size.x = SWATCH_WIDTH
	return picker


func _make_small_button(text : String, tooltip : String, on_pressed : Callable) -> Button:
	var button : Button = Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.theme_type_variation = &"SmallButton"
	button.pressed.connect(on_pressed)
	return button


# Outlined and only as wide as its text, centred in its line.
func _make_outline_button(text : String, tooltip : String, on_pressed : Callable) -> Button:
	var button : Button = _make_small_button(text, tooltip, on_pressed)
	button.theme_type_variation = &"OutlineButton"
	button.size_flags_horizontal = SIZE_SHRINK_CENTER
	return button


func _title_of(index : int) -> String:
	var extensions : Array = _blocks[index].extensions
	return ", ".join(extensions) if not extensions.is_empty() else "an unnamed language"


func _group_title(index : int, group : int) -> String:
	var group_name : String = _blocks[index].groups[group].name
	return group_name if not group_name.is_empty() else "group %d" % (group + 1)


# ".sh" → "sh"; a lone "." stays (files with no extension)
func _parse_extensions(text : String) -> Array:
	return _split(text).map(func(extension : String) -> String: return extension if extension == SyntaxSettings.NO_EXTENSION else extension.trim_prefix("."))


func _split(text : String) -> Array:
	return Array(text.split(",", false)).map(func(part): return part.strip_edges()).filter(func(part): return not part.is_empty())
