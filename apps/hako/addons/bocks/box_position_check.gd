extends SceneTree

# godot --headless --path . --script res://addons/bocks/box_position_check.gd
# Compares each visible box's top / left / bottom with where CodeEdit
# itself draws the box's first line, leftmost line and last line. Boxes
# start under the header line, except comments, folded and one-line ones,
# and kinds whose stylebox has Include header on.

const BLOCK : String = "func a():\n\tif x:\n\t\tpass\n\t\tpass\n\tvar y = 1\n\tfor i in 3:\n\t\tprint(i)\n"

var failures : int = 0


func _initialize() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(500, 400)
	code_edit.line_folding = true
	# an inner margin like the app theme's, so the text doesn't start at the gutter
	var style : StyleBoxEmpty = StyleBoxEmpty.new()
	style.set_content_margin_all(4)
	code_edit.add_theme_stylebox_override("normal", style)
	code_edit.text = BLOCK.repeat(20)
	root.add_child(code_edit)
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	await process_frame

	for wrap : int in [TextEdit.LINE_WRAPPING_NONE, TextEdit.LINE_WRAPPING_BOUNDARY]:
		code_edit.wrap_mode = wrap
		code_edit.unfold_all_lines()
		code_edit.fold_line(7)
		code_edit.fold_line(14)
		code_edit.scroll_vertical = 0
		await _check(code_edit, attachment, "wrap %d, folded, top" % wrap)
		code_edit.scroll_vertical = 30
		await _check(code_edit, attachment, "wrap %d, folded, scrolled" % wrap)
		# the folded func at line 7 sits right above the first line on screen
		code_edit.scroll_vertical = 8
		await _check(code_edit, attachment, "wrap %d, fold just above the screen" % wrap)

	# a long line that wraps inside a region
	code_edit.unfold_all_lines()
	code_edit.set_line(2, "\t\tpass # " + "long ".repeat(40))
	code_edit.scroll_vertical = 0
	await _check(code_edit, attachment, "wrapped line")

	await _check_fold_at_bottom(code_edit, attachment)
	await _check_header_skip(code_edit, attachment)
	await _check_nesting(code_edit, attachment)
	_check_styles(attachment.editor_renderer[code_edit])
	await _check_syntax_border(code_edit, attachment)
	for minimap : bool in [true, false]:
		for wrap : int in [TextEdit.LINE_WRAPPING_NONE, TextEdit.LINE_WRAPPING_BOUNDARY]:
			await _check_right_edge(code_edit, attachment, minimap, wrap)

	print("FAILURES: %d" % failures)
	quit()


# x, y and bottom of every box whose first line is on screen
func _check(code_edit : CodeEdit, attachment : BocksAttachment, label : String) -> void:
	attachment.update_current(code_edit)
	await process_frame
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	renderer.update_boxes()
	var checked : int = 0
	for region : RegionParser.Region in renderer.regions:
		var start : int = region.body[renderer.box_first_index(region)].line
		var start_rect : Rect2i = _first_char_rect(code_edit, start)
		if start_rect.position.y < 0:
			continue
		var left : float = start_rect.position.x
		for index : int in range(renderer.box_first_index(region), region.body.size()):
			var rect : Rect2i = _first_char_rect(code_edit, region.body[index].line)
			# lines scrolled off screen have no rect
			if rect.position.x >= 0:
				left = minf(left, rect.position.x)
		var end : int = region.end_line.line
		var end_rect : Rect2i = code_edit.get_rect_at_line_column(end, code_edit.get_line(end).length())
		var pos : Vector2 = renderer._get_region_pos(region)
		var bottom : float = pos.y + renderer._get_region_height(region, pos.y)
		_expect(absf(pos.x - left) < 1.0, "%s: line %d x %.1f, text at %d" % [label, start, pos.x, left])
		_expect(absf(pos.y - start_rect.position.y) < 1.0, "%s: line %d y %.1f, text at %d" % [label, start, pos.y, start_rect.position.y])
		if end_rect.position.y >= 0:
			_expect(absf(bottom - end_rect.end.y) < 1.0, "%s: line %d bottom %.1f, text ends at %d" % [label, end, bottom, end_rect.end.y])
		checked += 1
	_expect(checked > 0, "%s: no box on screen" % label)
	_check_drawn(renderer, label)


# the boxes drawn are every box on screen (found here by walking them all),
# deepest first so outer boxes draw over inner ones
func _check_drawn(renderer : BoxRenderer, label : String) -> void:
	var on_screen : Array = []
	for region : RegionParser.Region in renderer.regions:
		var pos : Vector2 = renderer._get_region_pos(region)
		if renderer._is_region_visible(pos.y, renderer._get_region_height(region, pos.y)):
			on_screen.append(region)
	var drawn : Array = renderer._visible_boxes().map(func(box : Array) -> RegionParser.Region: return box[0])
	var same : bool = drawn.size() == on_screen.size() and on_screen.all(func(region : RegionParser.Region) -> bool: return region in drawn)
	_expect(same, "%s: drew %d boxes, %d on screen" % [label, drawn.size(), on_screen.size()])
	for index : int in range(1, drawn.size()):
		_expect(drawn[index - 1].depth >= drawn[index].depth, "%s: box %d drawn before a deeper one" % [label, index])


# scrolled to the very bottom, a fold clamps the scroll: the text and the
# boxes must both follow it (Godot kept drawing from the old top line)
func _check_fold_at_bottom(code_edit : CodeEdit, attachment : BocksAttachment) -> void:
	for wrap : int in [TextEdit.LINE_WRAPPING_NONE, TextEdit.LINE_WRAPPING_BOUNDARY]:
		code_edit.wrap_mode = wrap
		code_edit.unfold_all_lines()
		code_edit.text = BLOCK.repeat(20)
		attachment.update_current(code_edit)
		await process_frame
		code_edit.scroll_vertical = 99999
		await process_frame
		await process_frame
		code_edit.fold_line(code_edit.get_line_count() - 8)
		await process_frame
		await process_frame
		var first_line : int = code_edit.get_first_visible_line()
		_expect(code_edit.get_scroll_pos_for_line(first_line) <= code_edit.scroll_vertical, "wrap %d: text top line %d behind the scroll %s" % [wrap, first_line, code_edit.scroll_vertical])
		await _check(code_edit, attachment, "wrap %d, fold at the bottom" % wrap)
	code_edit.unfold_all_lines()
	code_edit.text = BLOCK.repeat(20)


# [first line, last line, indent of the left edge] per box, by header line
func _check_header_skip(code_edit : CodeEdit, attachment : BocksAttachment) -> void:
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	if not code_edit.has_comment_delimiter("#"):
		code_edit.add_comment_delimiter("#", "", true)
	code_edit.text = "func a():\n\tif x:\n\t\tpass\n\tpass\nb {\n\tc\n}\n# one\n# two\n"
	attachment.update_current(code_edit)
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	renderer.update_boxes()
	var expected : Dictionary = {
		0: [1, 3, 1],  # under "func", at the body's tab
		1: [2, 2, 2],  # under "if"
		4: [5, 6, 0],  # brace: "}" back at column 0 keeps the box there
		7: [7, 8, 0],  # comment: holds its first line
	}
	for header : int in expected:
		_expect(_box_lines(renderer, _region_at(renderer, header)) == expected[header], "header %d: box %s, expected %s" % [header, _box_lines(renderer, _region_at(renderer, header)), expected[header]])

	# Include header: the box holds the header line, at the header's indent
	var theme : Theme = ThemeDB.get_project_theme()
	for kind_name : String in ["indent", "brace"]:
		theme.get_stylebox(kind_name, BoxRenderer.THEME_TYPE).set_meta(BoxRenderer.HEADER_META, true)
		theme.get_stylebox(kind_name, BoxRenderer.THEME_TYPE).emit_changed()
	var with_header : Dictionary = {0: [0, 3, 0], 1: [1, 2, 1], 4: [4, 6, 0], 7: [7, 8, 0]}
	for header : int in with_header:
		_expect(_box_lines(renderer, _region_at(renderer, header)) == with_header[header], "include header %d: box %s, expected %s" % [header, _box_lines(renderer, _region_at(renderer, header)), with_header[header]])
	for kind_name : String in ["indent", "brace"]:
		theme.get_stylebox(kind_name, BoxRenderer.THEME_TYPE).remove_meta(BoxRenderer.HEADER_META)
		theme.get_stylebox(kind_name, BoxRenderer.THEME_TYPE).emit_changed()
	_expect(_box_lines(renderer, _region_at(renderer, 0)) == expected[0], "include header off again")
	# the Godot editor's built-in boxes hold their header
	_expect(renderer._build_fallback_stylebox("indent").get_meta(BoxRenderer.HEADER_META, false), "built-in boxes include the header")

	code_edit.fold_line(0)
	attachment.update_current(code_edit)
	await process_frame
	renderer.update_boxes()
	_expect(_box_lines(renderer, _region_at(renderer, 0)) == [0, 0, 0], "folded: box %s" % [_box_lines(renderer, _region_at(renderer, 0))])
	code_edit.unfold_all_lines()


func _box_lines(renderer : BoxRenderer, region : RegionParser.Region) -> Array:
	if region == null:
		return []
	var first : int = renderer.box_first_index(region)
	var indent : int = roundi((renderer._get_region_pos(region).x - renderer.text_origin_x + renderer.editor_h_scroll) / renderer.char_width)
	return [region.body[first].line, region.end_line.line, indent / renderer.code_edit.indent_size]


# "func a" holds "for", both widest at "print(i)": the outer box steps out
func _check_nesting(code_edit : CodeEdit, attachment : BocksAttachment) -> void:
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	code_edit.text = BLOCK
	attachment.update_current(code_edit)
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	renderer.update_boxes()
	var outer : RegionParser.Region = _region_at(renderer, 0)
	var inner : RegionParser.Region = _region_at(renderer, 5)
	_expect(outer.nest_height == 1 and inner.nest_height == 0, "nest heights %d / %d" % [outer.nest_height, inner.nest_height])
	var outer_right : float = renderer._get_region_pos(outer).x + renderer._get_region_width(outer, renderer._get_region_pos(outer).x)
	var inner_right : float = renderer._get_region_pos(inner).x + renderer._get_region_width(inner, renderer._get_region_pos(inner).x)
	_expect(outer_right - inner_right == BoxRenderer.NEST_STEP, "outer right %.1f, inner right %.1f" % [outer_right, inner_right])


# both boxes hold a line longer than the editor: each stops at the text
# edge (padding included), with wrap on the inner one a step further in
func _check_right_edge(code_edit : CodeEdit, attachment : BocksAttachment, minimap : bool, wrap : int) -> void:
	code_edit.minimap_draw = minimap
	code_edit.minimap_width = 80
	code_edit.wrap_mode = wrap
	code_edit.text = "func a():\n\tif x:\n\t\tvar s = \"" + "word ".repeat(60) + "\"\n\tpass\n"
	attachment.update_current(code_edit)
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	renderer.update_boxes()
	var text_end : float = code_edit.size.x - 4 - (80 if minimap else 0)
	var label : String = "minimap %s, wrap %d" % [minimap, wrap]
	for start : int in [0, 1]:
		var region : RegionParser.Region = _region_at(renderer, start)
		var pos : Vector2 = renderer._get_region_pos(region)
		var padding : float = renderer.style_boxes[region.kind.kind_name].expand_margin_right
		var right : float = pos.x + renderer._get_region_width(region, pos.x) + padding
		var step : int = 0 if wrap == TextEdit.LINE_WRAPPING_NONE else BoxRenderer.NEST_STEP
		var expected : float = text_end - start * step
		_expect(absf(right - expected) < 0.5, "%s: line %d right %.1f, expected %.1f" % [label, start, right, expected])


# every region kind draws with its own stylebox from the project theme
func _check_styles(renderer : BoxRenderer) -> void:
	var theme : Theme = ThemeDB.get_project_theme()
	for kind_name : String in RegionParser.kind_names():
		var style : StyleBox = renderer.style_boxes.get(kind_name)
		_expect(style != null and style == theme.get_stylebox(kind_name, BoxRenderer.THEME_TYPE), "%s: not the theme's stylebox" % kind_name)
	_expect(renderer.style_boxes["indent"] != renderer.style_boxes["brace"], "indent and brace share a stylebox")


# flagged: the "func" box takes the keyword colour, the plain "b" box keeps its own
func _check_syntax_border(code_edit : CodeEdit, attachment : BocksAttachment) -> void:
	var highlighter : CodeHighlighter = CodeHighlighter.new()
	highlighter.keyword_colors = {"func": Color.RED}
	code_edit.syntax_highlighter = highlighter
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	code_edit.text = "func a():\n\tpass\nb:\n\tpass\n"
	attachment.update_current(code_edit)
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	renderer.update_boxes()
	var base : StyleBoxFlat = renderer.style_boxes["indent"]
	var func_box : StyleBoxFlat = renderer._style_for(_region_at(renderer, 0))
	_expect(func_box == base, "not flagged: own border")

	base.set_meta(BoxRenderer.SYNTAX_BORDER_META, true)
	func_box = renderer._style_for(_region_at(renderer, 0))
	_expect(func_box.border_color == Color(1, 0, 0, base.border_color.a), "func border %s" % func_box.border_color)
	_expect(renderer._style_for(_region_at(renderer, 2)) == base, "plain word keeps the set border")
	base.corner_radius_top_left += 1
	_expect(renderer._style_for(_region_at(renderer, 0)).corner_radius_top_left == base.corner_radius_top_left, "copy follows edits")
	base.corner_radius_top_left -= 1
	base.remove_meta(BoxRenderer.SYNTAX_BORDER_META)
	code_edit.syntax_highlighter = null


# the rect at column c is the character before it, so + 1
func _first_char_rect(code_edit : CodeEdit, line : int) -> Rect2i:
	return code_edit.get_rect_at_line_column(line, code_edit.get_first_non_whitespace_column(line) + 1)


func _region_at(renderer : BoxRenderer, start : int) -> RegionParser.Region:
	for region : RegionParser.Region in renderer.regions:
		if region.start_line.line == start:
			return region
	return null


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
