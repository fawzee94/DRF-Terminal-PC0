extends SceneTree

# godot --headless --path . --script res://addons/bocks/line_cache_check.gd
# 300 random edits and folds. After each one the parser's cached lines and
# regions must match a parse that reads every line fresh from the editor,
# regions sorted by first line. A box keeps its Region object across edits.

const POOL : Array[String] = [
	"func a():", "\tif x:", "\t\tpass", "\t\tvar s = 1", "", "", "# comment",
	"/* open", "close */", "y = \"str open", "str close\"", "b {", "}", "}, {",
	"\tvalue: 5 }", "x = \"{\"", "#region r", "#endregion", "\t\t}}", "z",
	]
const EDITS : int = 300

var failures : int = 0


func _initialize() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(600, 800)
	code_edit.line_folding = true
	code_edit.add_comment_delimiter("#", "", true)
	code_edit.add_comment_delimiter("/*", "*/", false)
	code_edit.add_string_delimiter("\"", "\"", false)
	code_edit.text = _random_lines(60)
	root.add_child(code_edit)
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	attachment.update_current(code_edit)
	await process_frame
	await process_frame
	var parser : RegionParser = attachment.editor_parser[code_edit]

	seed(7)
	for index : int in EDITS:
		var label : String = _random_edit(code_edit)
		parser.update_finalized_regions()
		var cached_lines : Array = _line_fields(parser)
		var cached_regions : Array = _region_fields(parser)
		var starts : Array = cached_regions.map(func(fields : Array) -> int: return fields[0])
		var sorted : Array = starts.duplicate()
		sorted.sort()
		if starts != sorted:
			failures += 1
			print("FAIL edit %d (%s): regions not sorted by first line %s" % [index, label, starts])
			break
		# the same parse, every line read fresh
		parser.request_parse()
		await process_frame
		var lines_ok : bool = cached_lines == _line_fields(parser)
		var regions_ok : bool = cached_regions == _region_fields(parser)
		if not lines_ok or not regions_ok:
			failures += 1
			print("FAIL edit %d (%s): lines %s, regions %s" % [index, label, lines_ok, regions_ok])
			_print_first_difference(cached_lines, _line_fields(parser))
			break
	await _check_identity(code_edit, parser)
	print("FAILURES: %d" % failures)
	quit()


func _check_identity(code_edit : CodeEdit, parser : RegionParser) -> void:
	code_edit.text = "x\nfunc a():\n\tif x:\n\t\tpass\n\tpass\n"
	parser.request_parse()
	await process_frame
	var outer : RegionParser.Region = _region_starting(parser, 1)
	var inner : RegionParser.Region = _region_starting(parser, 2)

	code_edit.insert_line_at(0, "y")
	parser.update_finalized_regions()
	_expect(outer and _region_starting(parser, 2) == outer, "line above: same outer box")
	_expect(inner and _region_starting(parser, 3) == inner, "line above: same inner box")

	code_edit.set_line(4, "\t\tvar typed = 1")
	parser.update_finalized_regions()
	_expect(_region_starting(parser, 3) == inner, "typing inside: same box")
	_expect(inner.end_line.line == 4 and inner.body.size() == 2, "reused box has fresh lines: end %d, body %d" % [inner.end_line.line, inner.body.size()])

	code_edit.set_line(3, "\tif y:")
	parser.update_finalized_regions()
	_expect(_region_starting(parser, 3) != inner, "header edited: a new box")


func _region_starting(parser : RegionParser, line : int) -> RegionParser.Region:
	for region : RegionParser.Region in parser.get_finalized_regions():
		if region.start_line.line == line:
			return region
	return null


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)


func _random_edit(code_edit : CodeEdit) -> String:
	var line : int = randi() % code_edit.get_line_count()
	match randi() % 6:
		0:
			code_edit.insert_line_at(line, POOL.pick_random())
			return "insert line %d" % line
		1:
			var last : int = mini(line + randi() % 4, code_edit.get_line_count() - 1)
			code_edit.remove_text(line, 0, last, code_edit.get_line(last).length())
			return "remove lines %d-%d" % [line, last]
		2:
			code_edit.set_line(line, POOL.pick_random())
			return "replace line %d" % line
		3:
			code_edit.set_caret_line(line)
			code_edit.set_caret_column(code_edit.get_line(line).length())
			code_edit.insert_text_at_caret("\n" + _random_lines(1 + randi() % 4))
			return "paste after line %d" % line
		4:
			if line + 1 < code_edit.get_line_count():
				code_edit.remove_text(line, code_edit.get_line(line).length(), line + 1, 0)
			return "join line %d" % line
		_:
			if code_edit.can_fold_line(line):
				code_edit.fold_line(line)
			else:
				code_edit.unfold_all_lines()
			return "fold %d" % line


func _random_lines(count : int) -> String:
	var lines : Array[String] = []
	for index : int in count:
		lines.append(POOL.pick_random())
	return "\n".join(lines)


func _line_fields(parser : RegionParser) -> Array:
	var fields : Array = []
	for data : RegionParser.LineData in parser._lines:
		fields.append([data.line, data.text, data.indent, data.is_empty, data.is_hidden,
				data.can_fold, data.is_folded, data.is_region_start, data.is_region_end,
				data.is_comment, data.trailing_brace_open, data.unmatched_close_count,
				data.kind.kind_name if data.kind else "", data.start_state])
	return fields


func _region_fields(parser : RegionParser) -> Array:
	var fields : Array = []
	for region : RegionParser.Region in parser.get_finalized_regions():
		fields.append([region.start_line.line, region.end_line.line, region.kind.kind_name,
				region.depth, region.nest_height, region.body.map(func(data : RegionParser.LineData) -> int: return data.line)])
	return fields


func _print_first_difference(cached : Array, fresh : Array) -> void:
	for index : int in maxi(cached.size(), fresh.size()):
		var a : Variant = cached[index] if index < cached.size() else null
		var b : Variant = fresh[index] if index < fresh.size() else null
		if a != b:
			print("  line %d\n    cached %s\n    fresh  %s" % [index, a, b])
			return
