@tool
class_name RegionParser
extends Node

# signals
signal regions_updated

# enums
enum SyntaxType {
	UNKNOWN,
	COMMENT,
	REGION_START,
	REGION_END,
	CODE,
	}

# constants
const REPARSE_DEBOUNCE_SECONDS : float = 0.08

# static variables

# @export variables
@export var code_edit : CodeEdit

# regular variables
# sorted by first line (the order they open in)
var finalized_regions : Array[Region] = []
var processed_lines : Array[LineData]
var open_regions : Array[Region]
var reparse_timer : Timer

var kinds : Array[RegionKind] = create_kinds()
var disabled_kinds : Array[String] = []
# a parse asked for while hidden, run when the editor shows
var _needs_parse : bool = false
# a deferred parse is already on its way this frame
var _parse_queued : bool = false
# folded lines at the last parse, to tell a fold from a resize
var _folds_at_parse : Array[int] = []
# visible line count at the last editor redraw: only a change in it can
# mean a fold, so the folded lines aren't read on every redraw
var _visible_lines_seen : int = -1
# one LineData per editor line, kept between parses so only edited lines
# are read again: null = edited since, empty = read everything
var _lines : Array[LineData] = []
# last parse's regions by first line: a region opening on the same line
# reuses its object, so a box stays the same box across edits
var _regions_by_start : Dictionary[LineData, Region] = {}

# @onready variables

# static methods

# the order is the classification priority: first kind whose
# detect() matches wins. RegionKindCode is the catch-all and must stay
# last. Add a new kind (e.g. brace matching) before it.
static func create_kinds() -> Array[RegionKind]:
	return [
		RegionKindPragma.new(),
		RegionKindComment.new(),
		RegionKindBrace.new(),
		RegionKindCode.new(),
		]


static func kind_names() -> Array[String]:
	var names : Array[String] = []
	for kind : RegionKind in create_kinds():
		names.append(kind.kind_name)
	return names


# overridden built-in virtual methods:

#func _init():
#func _enter_tree():

func _ready() -> void:
	reparse_timer = Timer.new()
	reparse_timer.one_shot = true
	reparse_timer.wait_time = REPARSE_DEBOUNCE_SECONDS
	add_child(reparse_timer)
	reparse_timer.timeout.connect(update_finalized_regions)

#func _process():
#func _physics_process():

# signal handling

func connect_signals() -> void:
	code_edit.text_changed.connect(on_text_changed)
	code_edit.lines_edited_from.connect(_on_lines_edited_from)
	code_edit.visibility_changed.connect(_on_visibility_changed)
	code_edit.draw.connect(_on_editor_drawn)


func disconnect_signals() -> void:
	if code_edit.text_changed.is_connected(on_text_changed):
		code_edit.text_changed.disconnect(on_text_changed)
	if code_edit.lines_edited_from.is_connected(_on_lines_edited_from):
		code_edit.lines_edited_from.disconnect(_on_lines_edited_from)
	if code_edit.visibility_changed.is_connected(_on_visibility_changed):
		code_edit.visibility_changed.disconnect(_on_visibility_changed)
	if code_edit.draw.is_connected(_on_editor_drawn):
		code_edit.draw.disconnect(_on_editor_drawn)

# signal firing

func on_text_changed():
	reparse_timer.start()


# CodeEdit has no fold signal, but a fold redraws it and changes the
# visible line count (so do wrapping resizes and new lines). Only a fold
# needs a parse now: resizes never, new lines wait for the debounce
func _on_editor_drawn() -> void:
	var visible_lines : int = code_edit.get_total_visible_line_count()
	if visible_lines == _visible_lines_seen:
		return
	_visible_lines_seen = visible_lines
	if code_edit.get_folded_lines() != _folds_at_parse:
		update_finalized_regions()


# keeps _lines lined up with the editor. from < to: lines added after
# from; from > to: lines removed after to; the line at the smaller one changed
func _on_lines_edited_from(from_line : int, to_line : int) -> void:
	if _lines.is_empty():
		return
	var first : int = mini(from_line, to_line)
	if maxi(from_line, to_line) >= _lines.size() + maxi(0, to_line - from_line):
		# out of step with the editor, read everything next time
		_lines.clear()
		return
	var lines : Array[LineData] = _lines.slice(0, first + 1)
	if to_line > from_line:
		# resize pads with nulls: the new lines, read at the next parse
		lines.resize(lines.size() + to_line - from_line)
	lines.append_array(_lines.slice(first + 1 + maxi(0, from_line - to_line)))
	lines[first] = null
	_lines = lines


func _on_visibility_changed() -> void:
	if _needs_parse and code_edit.is_visible_in_tree():
		update_finalized_regions()


# regular methods

func set_disabled_kinds(names : Array[String]) -> void:
	disabled_kinds = names
	request_parse()


# reads every line again at the end of the frame (something besides the
# text changed: settings, delimiters); asking again before then adds nothing
func request_parse() -> void:
	_lines.clear()
	if _parse_queued:
		return
	_parse_queued = true
	_run_requested_parse.call_deferred()


func get_finalized_regions() -> Array[Region]:
	return finalized_regions

func update_finalized_regions():
	# a hidden document waits until it's shown
	if not code_edit.is_visible_in_tree():
		_needs_parse = true
		return
	_needs_parse = false
	_folds_at_parse = code_edit.get_folded_lines()

	processed_lines = []
	# every region that opens, in order; the ones never closed are dropped at the end
	var opened : Array[Region] = []
	open_regions = []

	var previous_valid_line : LineData

	# main loop
	var line_count : int = code_edit.get_line_count()
	if _lines.size() != line_count:
		_lines.clear()
		_lines.resize(line_count)
	# the line above was read again, so this one may start inside a
	# different comment or string than when it was read
	var check_start : bool = false
	for line : int in line_count:
		var line_data : LineData = _lines[line]
		if line_data and check_start and line_data.start_state != _start_state(line):
			line_data = null
		check_start = line_data == null
		if not line_data:
			line_data = _read_line(line)
			_lines[line] = line_data
		_refresh_line(line_data, line)

		# jump hidden lines
		if line_data.is_hidden:
			continue

		if not line_data.is_empty:
			var previous_line : LineData = processed_lines.back() if not processed_lines.is_empty() else null

			# try closing open regions
			while not open_regions.is_empty():
				var last_open_region : Region = open_regions.back()
				var line_ends_region : LineData = last_open_region.kind.find_end(line_data, previous_valid_line, previous_line, last_open_region)
				if line_ends_region:
					last_open_region.end_line = line_ends_region
					open_regions.pop_back()
					_lift_parent_nest_height(last_open_region)

					# avoid duplicating end_line in region.body
					if last_open_region.body.back() != last_open_region.end_line:
						last_open_region.body.append(last_open_region.end_line)

				else:
					for region : Region in open_regions:
						region.body.append(line_data)
					break

			# try open regions
			if _can_open(line_data, previous_valid_line, previous_line):
				var open_region : Region = _open_region(line_data)
				opened.append(open_region)

				# to avoid closing multiple open regions
				if open_region.type == SyntaxType.REGION_START:
					_filter_out_region_start()

				open_region.depth = open_regions.size()
				open_regions.append(open_region)

			# update loop
			previous_valid_line = line_data

		processed_lines.append(line_data)

	# close what's still open innermost first, so each parent sees its child
	while not open_regions.is_empty():
		var region : Region = open_regions.pop_back()
		region.end_line = previous_valid_line
		_lift_parent_nest_height(region)

	# a region start dropped by _filter_out_region_start never got an end
	finalized_regions = opened.filter(func(region : Region) -> bool: return region.end_line != null)
	_regions_by_start.clear()
	for region : Region in finalized_regions:
		_regions_by_start[region.start_line] = region
	regions_updated.emit()


# private methods

func _run_requested_parse() -> void:
	_parse_queued = false
	update_finalized_regions()


func _can_open(line_data : LineData, previous_valid_line : LineData, previous_line : LineData) -> bool:
	if line_data.kind.kind_name in disabled_kinds:
		return false
	return line_data.kind.can_open(line_data, previous_valid_line, previous_line)


# the region still open below a closing one holds it, so it's at least one level taller
func _lift_parent_nest_height(child : Region) -> void:
	if open_regions.is_empty():
		return
	var parent : Region = open_regions.back()
	parent.nest_height = maxi(parent.nest_height, child.nest_height + 1)


func _filter_out_region_start() -> void:
	var is_not_region_start : Callable = (
			func(region : Region) : return false if region.type == SyntaxType.REGION_START else true
			)
	open_regions = open_regions.filter(is_not_region_start)


func _open_region(line : LineData) -> Region:
	var new_region : Region = _regions_by_start.get(line)
	if new_region and new_region.kind == line.kind:
		new_region.reset()
	else:
		new_region = Region.new()
	new_region.type = line.type
	new_region.kind = line.kind
	new_region.indent = line.indent
	new_region.start_line = line
	new_region.body.append(line)

	return new_region


func _classify(line_data : LineData) -> RegionKind:
	for kind : RegionKind in kinds:
		if kind.detect(line_data):
			return kind
	return kinds.back()


# what only the line's text (and the comments / strings it starts in) decides
func _read_line(line : int) -> LineData:
	var text : String = code_edit.get_line(line)
	var line_data : LineData = LineData.new()
	line_data.text = text
	line_data.is_empty = _is_whitespace_(text)
	line_data.start_state = _start_state(line)

	# no need for the rest of the data if line is empty
	if not line_data.is_empty:
		line_data.indent = code_edit.get_indent_level(line)
		line_data.is_region_start = code_edit.is_line_code_region_start(line)
		line_data.is_region_end = code_edit.is_line_code_region_end(line)
		line_data.is_comment = code_edit.is_in_comment(line) != -1
		line_data.trailing_brace_open = _ends_with_unquoted_brace(line, text, "{")
		line_data.unmatched_close_count = _count_unmatched_closes(line, text, "{", "}")

		line_data.kind = _classify(line_data)
		line_data.type = line_data.kind.syntax_type

	return line_data


# what can change without the line's text changing: its number, folds
# (lines around it decide whether it can fold), per-parse counters
func _refresh_line(line_data : LineData, line : int) -> void:
	line_data.line = line
	line_data.is_hidden = _is_line_hidden_(line)
	line_data.brace_closes_consumed = 0
	if not line_data.is_empty:
		line_data.can_fold = code_edit.can_fold_line(line)
		line_data.is_folded = code_edit.is_line_folded(line)


# which comment / string (delimiter index, -1 none) the line starts inside
func _start_state(line : int) -> Vector2i:
	return Vector2i(code_edit.is_in_comment(line, 0), code_edit.is_in_string(line, 0))


func _ends_with_unquoted_brace(line : int, text : String, brace : String) -> bool:
	var trimmed : String = text.strip_edges(false, true)
	if not trimmed.ends_with(brace):
		return false
	var column : int = trimmed.length() - 1
	return code_edit.is_in_string(line, column) == -1 and code_edit.is_in_comment(line, column) == -1


func _count_unmatched_closes(line : int, text : String, open_char : String, close_char : String) -> int:
	var depth : int = 0
	var unmatched : int = 0

	for column in text.length():
		var ch : String = text[column]
		if ch != open_char and ch != close_char:
			continue
		if code_edit.is_in_string(line, column) != -1 or code_edit.is_in_comment(line, column) != -1:
			continue

		if ch == open_char:
			depth += 1
		else:
			depth -= 1
			if depth < 0:
				unmatched += 1
				depth = 0

	return unmatched


func _is_whitespace_(text : String) -> bool:
	return text.strip_edges().is_empty()


func _is_line_hidden_(line: int) -> bool:
	return code_edit.get_visible_line_count_in_range(line, line) == 0


# inner classes

class LineData:
	var line : int
	var text : String
	var indent : int
	var is_empty : bool
	var is_hidden : bool
	var start_state : Vector2i
	var type : SyntaxType
	var kind : RegionKind
	var can_fold : bool
	var is_folded : bool
	var is_region_start : bool
	var is_region_end : bool
	var is_comment : bool
	var trailing_brace_open : bool
	var unmatched_close_count : int
	var brace_closes_consumed : int = 0


class Region:
	var type : SyntaxType
	var kind : RegionKind
	var indent : int
	var start_line : LineData
	var end_line : LineData
	var body : Array[LineData]
	# how many levels of boxes sit inside this one (0 = innermost)
	var nest_height : int = 0
	# how many boxes sit around this one (0 = outermost)
	var depth : int = 0

	# back to new, for reuse by the next parse
	func reset() -> void:
		end_line = null
		body = []
		nest_height = 0
		depth = 0
