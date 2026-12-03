class_name LanguageDelimiters
extends RefCounted

# Sets up a CodeEdit's comment / string delimiters and highlighter from
# the SyntaxSettings block for its file's extension.

# regular variables
var syntax : SyntaxSettings

# regular methods

func configure(code_edit : CodeEdit, path : String) -> void:
	code_edit.clear_string_delimiters()
	code_edit.clear_comment_delimiters()
	var block : Dictionary = syntax.block_for(path)
	_set_font(code_edit, block.get("font", ""))
	if block.is_empty():
		code_edit.syntax_highlighter = null
		return

	var highlighter : CodeHighlighter = _build_highlighter(block, code_edit.get_theme_color("font_color"))
	for start : String in _strings(block):
		_add_string(code_edit, highlighter, start, block.string_color)
	if not block.line_comment.is_empty():
		_add_comment(code_edit, highlighter, block.line_comment, "", block.comment_color)
	if not block.block_comment_start.is_empty():
		_add_comment(code_edit, highlighter, block.block_comment_start, block.block_comment_end, block.comment_color)
	for group : Dictionary in block.groups:
		for keyword : String in group.keywords:
			# First group wins a keyword, like the panel's warning says.
			if not highlighter.has_keyword_color(keyword):
				highlighter.add_keyword_color(keyword, group.color)
	code_edit.syntax_highlighter = highlighter


# private methods

func _strings(block : Dictionary) -> Array[String]:
	var starts : Array[String] = []
	if block.double_quotes:
		starts.append("\"")
	if block.single_quotes:
		starts.append("'")
	return starts


# Godot refuses a start key used twice, so a clash in the settings
# (e.g. comment "'") is skipped instead of erroring.
func _add_string(code_edit : CodeEdit, highlighter : CodeHighlighter, quote : String, color : Color) -> void:
	if code_edit.has_string_delimiter(quote) or code_edit.has_comment_delimiter(quote):
		return
	code_edit.add_string_delimiter(quote, quote)
	highlighter.add_color_region(quote, quote, color)


# An empty end makes a line comment (runs to the end of the line).
func _add_comment(code_edit : CodeEdit, highlighter : CodeHighlighter, start : String, end : String, color : Color) -> void:
	if code_edit.has_string_delimiter(start) or code_edit.has_comment_delimiter(start):
		return
	code_edit.add_comment_delimiter(start, end, end.is_empty())
	highlighter.add_color_region(start, end, color, end.is_empty())


# one highlighter per document: Godot binds a highlighter to a single
# TextEdit and caches colors by line number, so sharing one across
# documents draws another document's colors
# An unchecked kind is drawn in the plain text colour.
func _build_highlighter(block : Dictionary, plain : Color) -> CodeHighlighter:
	var highlighter : CodeHighlighter = CodeHighlighter.new()
	highlighter.number_color = block.number_color if block.numbers else plain
	highlighter.symbol_color = block.symbol_color if block.symbols else plain
	highlighter.function_color = block.function_color if block.functions else plain
	highlighter.member_variable_color = block.member_color if block.members else plain
	return highlighter


# The language's own font, or none so the Theme code font shows.
func _set_font(code_edit : CodeEdit, choice : String) -> void:
	# Same font as before: keep it, a new one would redo every glyph.
	if code_edit.get_meta("font_choice", "") == choice and (choice.is_empty() or code_edit.has_theme_font_override("font")):
		return
	code_edit.set_meta("font_choice", choice)
	code_edit.remove_theme_font_override("font")
	if not choice.is_empty():
		# Without the override this is the Theme code font: the fallback.
		code_edit.add_theme_font_override("font", FontChoice.make(choice, code_edit.get_theme_font("font")))
