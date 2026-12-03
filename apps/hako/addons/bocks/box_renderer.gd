@tool
class_name BoxRenderer
extends Control

# signals

# enums

# constants
const BOX_BORDER_WIDTH : int = 1
const BOX_CORNER_RADIUS : int = 4
const BOX_PADDING : int = 10
const BOX_PADDING_LEFT : int = 4
# each level of boxes inside pushes the right edge out this far
const NEST_STEP : int = 6
# one stylebox per region kind, named after it ("indent", "comment", ...)
const THEME_TYPE : String = "Boxes"
# a stylebox with this meta set to true takes its border colour from the
# syntax colour of the region's first word
const SYNTAX_BORDER_META : StringName = &"border_from_syntax"
# kinds that do that in the Godot editor (no theme there, so no settings)
const SYNTAX_BORDER_FALLBACK_KINDS : Array[String] = ["indent", "brace"]
# a stylebox with this meta set to true boxes the header line too (the
# Godot editor's built-in boxes all do)
const HEADER_META : StringName = &"box_header"
# fill of the innermost box around the caret: theme colour, or this in the
# Godot editor (no theme there)
const CARET_FILL : String = "caret_fill"
const CARET_FILL_FALLBACK : Color = Color(1.0, 1.0, 1.0, 0.04)
# border alpha (percent) of the box around the caret: theme constant, or this
const CARET_BORDER_ALPHA : String = "caret_border_alpha"
const CARET_BORDER_ALPHA_FALLBACK : int = 80
# seconds for the caret box to fade in / out
const CARET_FADE_IN : float = 0.2
const CARET_FADE_OUT : float = 0.35

# static variables

# @export variables
@export var code_edit : CodeEdit
@export var region_parser : RegionParser

# regular variables
#region EDITOR VISUAL DATA
var editor_height : float
var line_height : int
var gutters_width : float
var text_end_x : float
var char_width : float
var text_origin_x : float
var editor_h_scroll : float
var editor_top_margin : float
#endregion

var style_boxes : Dictionary[String, StyleBox] = {}
# copies of a kind's stylebox with a syntax border colour, "kind/colour" -> copy
var _tinted : Dictionary[String, StyleBox] = {}
# the innermost box around the caret, null if none
var _caret_region : RegionParser.Region
# how far each box has faded towards the caret look (0..1), while above 0
var _caret_weights : Dictionary[RegionParser.Region, float] = {}
# the fade running on each box
var _caret_tweens : Dictionary[RegionParser.Region, Tween] = {}
# a copy of each fading box's style, recoloured as it fades
var _caret_styles : Dictionary[RegionParser.Region, StyleBoxFlat] = {}

var colors : Dictionary[String, Color] = {
	"Invisible" : Color(0.0, 0.0, 0.0, 0.0),
	"Default" : Color(0.969, 0.98, 0.996, 0.051),
	"Default Fill" : Color(0.0, 0.0, 0.0, 0.008),
	"Comment" : Color(0.988, 0.992, 0.996, 0.157),
	"Code Region" : Color(0.852, 0.496, 0.947, 0.286),
	"Code Block" : Color(0.235, 0.714, 0.937, 0.498),
}

var box_border_colors : Dictionary[String, Color] = {
	"indent" : colors["Code Block"],
	"brace" : colors["Code Block"],
	"comment" : colors["Comment"],
	"pragma" : colors["Code Region"],
}

var box_fill_colors : Dictionary[String, Color] = {
	"indent" : colors["Default Fill"],
	"brace" : colors["Default Fill"],
	"comment" : colors["Default Fill"],
	"pragma" : colors["Default Fill"],
}

# the parser's regions, sorted by first line (drawing stops below the screen)
var regions : Array[RegionParser.Region]

# max text width per region is expensive to walk (whole region body) and
# only changes when the parse result changes, not on every scroll/resize -
# keyed by Region instance, cleared whenever regions_updated fires
var _width_cache : Dictionary[RegionParser.Region, float] = {}
# left edge (indent columns) of boxes that start under their header, same lifetime
var _indent_cache : Dictionary[RegionParser.Region, int] = {}
# what the boxes' layout depends on, as of the last editor redraw
var _editor_layout : Array = []

# @onready variables

# static methods

# the deepest region whose lines (first and last included) hold the line
static func innermost_region_at(all_regions : Array[RegionParser.Region], line : int) -> RegionParser.Region:
	var found : RegionParser.Region = null
	for region : RegionParser.Region in all_regions:
		if region.start_line.line <= line and line <= region.end_line.line:
			if found == null or region.depth > found.depth:
				found = region
	return found

# a folded region of a kind that hides then (pragma) draws no box
static func is_drawn(region : RegionParser.Region) -> bool:
	return region.kind.boxes_when_folded or not region.start_line.is_folded

# overridden built-in virtual methods:

func _ready() -> void:
	_set_node_options()
	_cache_styleboxes()


#func _enter_tree():
#func _ready():
#func _process():
#func _physics_process():


# read the editor's layout now: when resized fires, CodeEdit hasn't placed
# its scrollbar yet, so values read then lag a resize behind
func _draw() -> void:
	if not code_edit:
		return
	_update_editor_visual_data()
	_draw_boxes()


# the caret fill and border alpha are theme values, Settings can change them
func _notification(what : int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_caret_styles.clear()
		queue_redraw()


# signal handling

func connect_signals() -> void:
	if code_edit:
		region_parser.regions_updated.connect(_on_regions_updated)
		
		code_edit.draw.connect(_on_editor_drawn)
		code_edit.caret_changed.connect(_on_caret_changed)
		
		var v_scroll : VScrollBar = code_edit.get_v_scroll_bar()
		if v_scroll:
			v_scroll.value_changed.connect(on_value_changed)
		
		var h_scroll : HScrollBar = code_edit.get_h_scroll_bar()
		if h_scroll:
			h_scroll.value_changed.connect(on_value_changed)


func disconnect_signals() -> void:
	if region_parser.regions_updated.is_connected(_on_regions_updated):
		region_parser.regions_updated.disconnect(_on_regions_updated)
		
	if code_edit.draw.is_connected(_on_editor_drawn):
		code_edit.draw.disconnect(_on_editor_drawn)

	if code_edit.caret_changed.is_connected(_on_caret_changed):
		code_edit.caret_changed.disconnect(_on_caret_changed)
	
	var v_scroll := code_edit.get_v_scroll_bar()
	if v_scroll:
		if v_scroll.value_changed.is_connected(on_value_changed):
			v_scroll.value_changed.disconnect(on_value_changed)
	
	var h_scroll := code_edit.get_h_scroll_bar()
	if h_scroll:
		if h_scroll.value_changed.is_connected(on_value_changed):
			h_scroll.value_changed.disconnect(on_value_changed)


# signal firing

func _on_style_changed() -> void:
	# Include header may have changed which lines the box holds
	_width_cache.clear()
	_indent_cache.clear()
	_tinted.clear()
	_caret_styles.clear()
	queue_redraw()


func _on_caret_changed() -> void:
	_set_caret_region(_caret_region_now())


func _on_regions_updated():
	# regions changed, so any cached width is for a now-gone Region instance
	_width_cache.clear()
	_indent_cache.clear()
	regions = region_parser.get_finalized_regions()
	_forget_gone_highlights()
	update_boxes()


func on_value_changed(_value : float) -> void:
	update_boxes()


# the editor redraws for anything (a caret blink too); boxes only when
# their layout moved: resize, settings, zoom, folding. Line widths may
# have changed with it, so they're measured again
func _on_editor_drawn() -> void:
	var layout : Array = _editor_layout_now()
	if layout == _editor_layout:
		return
	_editor_layout = layout
	_width_cache.clear()
	update_boxes()
	# after the frame: setting the scroll mid-redraw wouldn't redraw again
	_resync_scroll.call_deferred()


# regular methods

func update_boxes() -> void:
	_set_caret_region(_caret_region_now())
	_update_editor_visual_data()
	queue_redraw()


# index in region.body of the box's first line: 1 skips the header line,
# 0 when the box holds it (comments, or the kind's stylebox says so) or
# there's nothing under it
func box_first_index(region : RegionParser.Region) -> int:
	var holds_header : bool = region.kind.boxes_first_line or style_boxes[region.kind.kind_name].get_meta(HEADER_META, false)
	if holds_header or region.start_line.is_folded or region.body.size() < 2:
		return 0
	return 1


# private methods

func _set_node_options() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


# the standalone app's project theme defines "Boxes" styleboxes; inside the
# Godot editor there is no such theme, so the built-in boxes are used
func _cache_styleboxes() -> void:
	for kind_name : String in RegionParser.kind_names():
		if has_theme_stylebox(kind_name, THEME_TYPE):
			style_boxes[kind_name] = get_theme_stylebox(kind_name, THEME_TYPE)
		else:
			style_boxes[kind_name] = _build_fallback_stylebox(kind_name)
		# copies go stale when Settings edits the original (corners, fill, ...)
		style_boxes[kind_name].changed.connect(_on_style_changed)


func _build_fallback_stylebox(kind_name : String) -> StyleBox:
	var new_style_box : StyleBoxFlat = StyleBoxFlat.new()
	new_style_box.bg_color = box_fill_colors[kind_name]
	new_style_box.border_color = box_border_colors[kind_name]
	new_style_box.set_border_width_all(BOX_BORDER_WIDTH)
	new_style_box.set_corner_radius_all(BOX_CORNER_RADIUS)
	new_style_box.expand_margin_right = BOX_PADDING
	new_style_box.expand_margin_left = BOX_PADDING_LEFT
	new_style_box.anti_aliasing = true
	new_style_box.set_meta(SYNTAX_BORDER_META, kind_name in SYNTAX_BORDER_FALLBACK_KINDS)
	new_style_box.set_meta(HEADER_META, true)
	return new_style_box


func _style_for(region : RegionParser.Region) -> StyleBox:
	var base : StyleBox = style_boxes[region.kind.kind_name]
	if not base is StyleBoxFlat or not base.get_meta(SYNTAX_BORDER_META, false):
		return base
	var color : Color = _first_word_color(region.start_line.line)
	# a plain word has no syntax colour of its own, keep the set border
	if color == code_edit.get_theme_color("font_color"):
		return base
	var key : String = region.kind.kind_name + "/" + color.to_html()
	if not key in _tinted:
		var tinted : StyleBoxFlat = base.duplicate()
		tinted.border_color = Color(color, base.border_color.a)
		_tinted[key] = tinted
	return _tinted[key]


# the highlighter lists the column where each colour starts; the word's
# colour is the last one starting at or before it
func _first_word_color(line : int) -> Color:
	var color : Color = code_edit.get_theme_color("font_color")
	if not code_edit.syntax_highlighter:
		return color
	var column : int = code_edit.get_first_non_whitespace_column(line)
	var starts : Dictionary = code_edit.syntax_highlighter.get_line_syntax_highlighting(line)
	var best : int = -1
	for start : int in starts:
		if start <= column and start > best:
			best = start
			color = starts[start].color
	return color


func _update_editor_visual_data() -> void:
	var editor_size : Vector2 = code_edit.size
	editor_height = editor_size.y
	line_height = code_edit.get_line_height()
	
	gutters_width = code_edit.get_total_gutter_width()
	char_width = _get_char_width()

	# text sits between the gutters and the minimap, inside the editor's own margin
	var style : StyleBox = code_edit.get_theme_stylebox("normal")
	text_origin_x = gutters_width + style.get_margin(SIDE_LEFT)
	text_end_x = editor_size.x - style.get_margin(SIDE_RIGHT)
	if code_edit.minimap_draw:
		text_end_x -= code_edit.minimap_width
	# without a minimap the scrollbar is what cuts the text off
	var v_scroll : VScrollBar = code_edit.get_v_scroll_bar()
	if v_scroll.visible:
		text_end_x = minf(text_end_x, v_scroll.position.x)
	editor_h_scroll = code_edit.scroll_horizontal
	editor_top_margin = style.get_margin(SIDE_TOP)


# Godot glitch: scrolled to the bottom, a fold clamps the scrollbar but
# CodeEdit keeps drawing from the old top line (text past the end), and
# boxes follow the scrollbar. Setting the scroll to itself re-syncs it
func _resync_scroll() -> void:
	var first_line : int = code_edit.get_first_visible_line()
	var top : float = code_edit.get_scroll_pos_for_line(first_line)
	var rows : int = code_edit.get_line_wrap_count(first_line) + 1
	if code_edit.scroll_vertical < top or code_edit.scroll_vertical >= top + rows:
		code_edit.scroll_vertical = code_edit.scroll_vertical


# scroll isn't here: it has its own signals and keeps the widths
func _editor_layout_now() -> Array:
	var v_scroll : VScrollBar = code_edit.get_v_scroll_bar()
	return [code_edit.size, v_scroll.visible, v_scroll.position.x,
		code_edit.minimap_draw, code_edit.minimap_width,
		code_edit.get_total_gutter_width(), code_edit.get_line_height(),
		_get_char_width(), code_edit.wrap_mode,
		code_edit.get_total_visible_line_count()]


func _draw_boxes() -> void:
	for box : Array in _visible_boxes():
		var region : RegionParser.Region = box[0]
		var style : StyleBox = _style_for(region)
		var weight : float = _caret_weights.get(region, 0.0)
		if weight > 0.0:
			style = _caret_style(region, style, weight)
		draw_style_box(style, box[1])


# [region, rect] of each box on screen, deepest first so outer boxes draw
# over inner ones. Only regions near the screen get their pixels worked out.
func _visible_boxes() -> Array[Array]:
	var boxes : Array[Array] = []
	var line_count : int = code_edit.get_line_count()
	var first_line : int = _line_above(code_edit.get_first_visible_line())
	for region : RegionParser.Region in regions:
		# ends above the screen, or parsed before lines were deleted
		if region.end_line.line < first_line or region.end_line.line >= line_count:
			continue
		if not is_drawn(region):
			continue
		var pos : Vector2 = _get_region_pos(region)
		# sorted by first line: every region after this starts lower too
		if pos.y >= editor_height:
			break
		var height : float = _get_region_height(region, pos.y)
		if not _is_region_visible(pos.y, height):
			continue
		var width : float = _get_region_width(region, pos.x)
		boxes.append([region, Rect2(pos, Vector2(width, height))])
	boxes.sort_custom(func(a : Array, b : Array) -> bool: return a[0].depth > b[0].depth)
	return boxes


# moving inside the same box changes nothing; into another box, the old
# one fades out while the new one fades in
# the innermost box around the caret that is drawn: on a folded pragma
# line, the box around it
func _caret_region_now() -> RegionParser.Region:
	return innermost_region_at(regions.filter(is_drawn), code_edit.get_caret_line())


func _set_caret_region(region : RegionParser.Region) -> void:
	if region == _caret_region:
		return
	if _caret_region:
		_fade_caret_box(_caret_region, 0.0, CARET_FADE_OUT)
	_caret_region = region
	if region:
		_fade_caret_box(region, 1.0, CARET_FADE_IN)


# starts from wherever the box is now, so a fade cut short doesn't jump
func _fade_caret_box(region : RegionParser.Region, target : float, seconds : float) -> void:
	if region in _caret_tweens:
		_caret_tweens[region].kill()
	var tween : Tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_method(_set_caret_weight.bind(region), _caret_weights.get(region, 0.0), target, seconds)
	tween.finished.connect(_on_caret_fade_finished.bind(region, tween))
	_caret_tweens[region] = tween


func _set_caret_weight(weight : float, region : RegionParser.Region) -> void:
	_caret_weights[region] = weight
	queue_redraw()


# a box faded all the way out is forgotten
func _on_caret_fade_finished(region : RegionParser.Region, tween : Tween) -> void:
	if _caret_tweens.get(region) != tween:
		return
	_caret_tweens.erase(region)
	if _caret_weights.get(region, 0.0) <= 0.0:
		_forget_highlight(region)


# boxes the new parse doesn't have any more stop fading
func _forget_gone_highlights() -> void:
	for region : RegionParser.Region in _caret_weights.keys():
		if not region in regions:
			_forget_highlight(region)
	if _caret_region and not _caret_region in regions:
		_caret_region = null


func _forget_highlight(region : RegionParser.Region) -> void:
	if region in _caret_tweens:
		_caret_tweens[region].kill()
		_caret_tweens.erase(region)
	_caret_weights.erase(region)
	_caret_styles.erase(region)


# the box's own style blended towards the caret look: fill to the caret
# fill, border alpha to the caret border alpha (border colour kept)
func _caret_style(region : RegionParser.Region, base : StyleBox, weight : float) -> StyleBox:
	if not base is StyleBoxFlat:
		return base
	var copy : StyleBoxFlat = _caret_styles.get(region)
	# rebuilt when the box's style changes (Settings, a new syntax colour)
	if copy == null or copy.get_meta(&"caret_base") != base:
		copy = base.duplicate()
		copy.set_meta(&"caret_base", base)
		_caret_styles[region] = copy
	copy.bg_color = base.bg_color.lerp(_caret_fill(), weight)
	copy.border_color = Color(base.border_color, lerpf(base.border_color.a, _caret_border_alpha(), weight))
	return copy


func _caret_fill() -> Color:
	return get_theme_color(CARET_FILL, THEME_TYPE) if has_theme_color(CARET_FILL, THEME_TYPE) else CARET_FILL_FALLBACK


func _caret_border_alpha() -> float:
	var percent : int = get_theme_constant(CARET_BORDER_ALPHA, THEME_TYPE) if has_theme_constant(CARET_BORDER_ALPHA, THEME_TYPE) else CARET_BORDER_ALPHA_FALLBACK
	return percent / 100.0


# the shown line above this one (folded lines skipped): it can still
# poke into the editor's top margin
func _line_above(line : int) -> int:
	line -= 1
	while line > 0 and code_edit.get_visible_line_count_in_range(line, line) == 0:
		line -= 1
	return line


func _is_region_visible(pos_y : float, height : float) -> bool:
	return pos_y < editor_height and pos_y + height > 0


func _get_region_pos(region : RegionParser.Region) -> Vector2:
	var first : int = box_first_index(region)
	# indent is in columns (a tab counts as indent_size), the font is monospace
	var indent : int = region.indent if first == 0 else _box_indent(region)
	var pos_x : float = maxf(0, text_origin_x + indent * char_width - editor_h_scroll)
	var pos_y : float = _get_line_top(region.body[first].line)
	return Vector2(pos_x, pos_y)


# the leftmost of the lines under the header, so a "}" back at the
# header's column stays inside
func _box_indent(region : RegionParser.Region) -> int:
	if not region in _indent_cache:
		var indent : int = region.body[1].indent
		for index : int in range(2, region.body.size()):
			indent = mini(indent, region.body[index].indent)
		_indent_cache[region] = indent
	return _indent_cache[region]


func _get_region_height(region : RegionParser.Region, start_pos_y : float) -> float:
	# bottom of the end line's last wrapped row
	var end_line : int = region.end_line.line
	var last_row : int = code_edit.get_line_wrap_count(end_line)
	return _get_line_top(end_line, last_row) + line_height - start_pos_y


# get_scroll_pos_for_line counts rows the way the scrollbar does: folded
# lines skipped, wrapped rows added. Works for lines off screen too.
# ponytail: walks the lines above when folds / wraps exist, per region per
# redraw; cache the row of each line per redraw if scrolling gets slow
func _get_line_top(line : int, wrap_index : int = 0) -> float:
	var rows_above : float = code_edit.get_scroll_pos_for_line(line, wrap_index) - code_edit.scroll_vertical
	return rows_above * line_height + editor_top_margin


func _get_region_width(region : RegionParser.Region, start_pos_x : float) -> float:
	var max_width : float = _width_cache.get(region, -1.0)
	if max_width < 0.0:
		max_width = _measure_region_max_width(region)
		_width_cache[region] = max_width

	# line width is measured from where the text starts
	var width : float = maxf(0, text_origin_x + max_width - editor_h_scroll - start_pos_x)
	width += region.nest_height * NEST_STEP

	# stop at the text edge, padding included
	# expand_margin_right is drawn outside the rect (StyleBoxFlat / Texture only)
	var padding : Variant = style_boxes[region.kind.kind_name].get("expand_margin_right")
	if padding == null:
		padding = 0.0
	var limit : float = text_end_x - padding
	# wrap on: each box around this one claims a step, so nested boxes at the
	# edge keep separate edges; wrap off they share it, a step in would cut text
	if code_edit.wrap_mode != TextEdit.LINE_WRAPPING_NONE:
		limit -= region.depth * NEST_STEP
	return minf(width, maxf(0, limit - start_pos_x))


func _measure_region_max_width(region : RegionParser.Region) -> float:
	var max_width : float = 0

	# loop through the lines the box holds
	for index : int in range(box_first_index(region), region.body.size()):
		var line_data : RegionParser.LineData = region.body[index]
		var line : int = line_data.line
		var wrap_count : int = code_edit.get_line_wrap_count(line) + 1

		# a wrapped line fills the editor, so the box goes to the edge
		if wrap_count > 1:
			return INF

		# loop through line wrap and get line width
		for i in wrap_count:
			var line_width : float = code_edit.get_line_width(line, i)

			if i > 0:
				line_width += line_data.indent * char_width

			if line_width > max_width:
				max_width = line_width

	return max_width

# CodeEdit places characters at the unrounded space advance; the shaped
# string size would round it and drift a pixel per few columns
func _get_char_width() -> float:
	var font : Font = code_edit.get_theme_font("font")
	var font_size : int = code_edit.get_theme_font_size("font_size")
	return font.get_char_size(" ".unicode_at(0), font_size).x


# inner classes
