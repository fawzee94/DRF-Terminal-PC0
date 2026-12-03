class_name BoxStyles
extends RefCounted

# Border, fill and corners per region kind, written straight onto the
# project theme's "Boxes" styleboxes. Every BoxRenderer draws with those
# same objects, so a change shows in every open document (a stylebox edit
# redraws whoever draws it, no theme notification needed).

# constants
const SETTINGS_PATH : String = "user://box_styles.cfg"
const BORDER : String = "border"
const FILL : String = "fill"
const CORNERS : String = "corners"
# true: the border takes the syntax colour of the region's first word
const SYNTAX : String = "syntax"
# percent, 0.1 steps (fills sit below 1 %)
const BORDER_ALPHA : String = "border_alpha"
const FILL_ALPHA : String = "fill_alpha"
# true: the box holds its header line too (no row for kinds that always do)
const HEADER : String = "header"
const VALUE_IDS : Array[String] = [BORDER, BORDER_ALPHA, SYNTAX, FILL, FILL_ALPHA, CORNERS, HEADER]
# not a kind: the box around the caret. Its fill and fill alpha (a theme
# colour) and its border alpha (whole percent, a theme constant set in
# memory only)
const CARET : String = "caret"
const CARET_IDS : Array[String] = [FILL, FILL_ALPHA, BORDER_ALPHA]

# regular variables
var theme : Theme = ThemeDB.get_project_theme()
var _boxes : Dictionary[String, StyleBoxFlat] = {}
var _ids : Dictionary[String, Array] = {}
var _defaults : Dictionary[String, Dictionary] = {}
var _config : ConfigFile = ConfigFile.new()

# overridden built-in virtual methods:

func _init() -> void:
	_read_defaults()


# regular methods

func load_saved() -> void:
	_config.load(SETTINGS_PATH)
	for kind_name : String in kinds():
		for id : String in ids(kind_name):
			if _config.has_section_key(kind_name, id):
				_apply(kind_name, id, _config.get_value(kind_name, id))
	if has_caret():
		for id : String in CARET_IDS:
			if _config.has_section_key(CARET, id):
				_apply(CARET, id, _config.get_value(CARET, id))


# kinds that have a stylebox in the theme, in RegionParser order
func kinds() -> Array[String]:
	var names : Array[String] = []
	for kind_name : String in RegionParser.kind_names():
		if kind_name in _boxes:
			names.append(kind_name)
	return names


# the values a kind has a row for
func ids(kind_name : String) -> Array:
	return _ids[kind_name]


# false when the theme has no caret fill colour
func has_caret() -> bool:
	return CARET in _defaults


func current(kind_name : String, id : String) -> Variant:
	return _config.get_value(kind_name, id, default(kind_name, id))


func default(kind_name : String, id : String) -> Variant:
	return _defaults[kind_name][id]


func set_value(kind_name : String, id : String, new_value : Variant) -> void:
	_apply(kind_name, id, new_value)
	_config.set_value(kind_name, id, new_value)
	_config.save(SETTINGS_PATH)


func reset(kind_name : String, id : String) -> void:
	_apply(kind_name, id, default(kind_name, id))
	if _config.has_section_key(kind_name, id):
		_config.erase_section_key(kind_name, id)
	_config.save(SETTINGS_PATH)


func reset_all() -> void:
	for kind_name : String in kinds():
		for id : String in ids(kind_name):
			_apply(kind_name, id, default(kind_name, id))
	if has_caret():
		for id : String in CARET_IDS:
			_apply(CARET, id, default(CARET, id))
	_config.clear()
	_config.save(SETTINGS_PATH)


# private methods

# colours are kept opaque for the pickers, their alpha is its own value;
# corners keep their ratio to the top-left one (a double corner stays double)
func _read_defaults() -> void:
	for kind : RegionKind in RegionParser.create_kinds():
		var kind_name : String = kind.kind_name
		var box : StyleBoxFlat = theme.get_stylebox(kind_name, BoxRenderer.THEME_TYPE) as StyleBoxFlat
		if box == null:
			continue
		_boxes[kind_name] = box
		_ids[kind_name] = VALUE_IDS.filter(func(id : String) -> bool: return id != HEADER or not kind.boxes_first_line)
		var top_left : int = box.corner_radius_top_left
		var ratios : Array[float] = []
		for corner : int in 4:
			ratios.append(1.0 if top_left == 0 else float(box.get_corner_radius(corner)) / top_left)
		_defaults[kind_name] = {
			BORDER: Color(box.border_color, 1.0),
			FILL: Color(box.bg_color, 1.0),
			CORNERS: top_left,
			SYNTAX: box.get_meta(BoxRenderer.SYNTAX_BORDER_META, false),
			HEADER: box.get_meta(BoxRenderer.HEADER_META, false),
			BORDER_ALPHA: box.border_color.a * 100,
			FILL_ALPHA: box.bg_color.a * 100,
			"ratios": ratios,
		}
	if theme.has_color(BoxRenderer.CARET_FILL, BoxRenderer.THEME_TYPE):
		var fill : Color = theme.get_color(BoxRenderer.CARET_FILL, BoxRenderer.THEME_TYPE)
		# the renderer's own default: the theme only ever holds what we set
		_defaults[CARET] = {FILL: Color(fill, 1.0), FILL_ALPHA: fill.a * 100, BORDER_ALPHA: BoxRenderer.CARET_BORDER_ALPHA_FALLBACK}


func _apply(kind_name : String, id : String, new_value : Variant) -> void:
	if kind_name == CARET:
		_apply_caret(id, new_value)
		return
	var box : StyleBoxFlat = _boxes[kind_name]
	var defaults : Dictionary = _defaults[kind_name]
	match id:
		BORDER:
			box.border_color = Color(new_value, box.border_color.a)
		BORDER_ALPHA:
			box.border_color.a = new_value / 100.0
		FILL:
			box.bg_color = Color(new_value, box.bg_color.a)
		FILL_ALPHA:
			box.bg_color.a = new_value / 100.0
		CORNERS:
			for corner : int in 4:
				box.set_corner_radius(corner, roundi(new_value * defaults.ratios[corner]))
		SYNTAX:
			# meta isn't a property, so tell the boxes to redraw
			box.set_meta(BoxRenderer.SYNTAX_BORDER_META, new_value)
			box.emit_changed()
		HEADER:
			box.set_meta(BoxRenderer.HEADER_META, new_value)
			box.emit_changed()


func _apply_caret(id : String, new_value : Variant) -> void:
	var fill : Color = theme.get_color(BoxRenderer.CARET_FILL, BoxRenderer.THEME_TYPE)
	match id:
		BORDER_ALPHA:
			theme.set_constant(BoxRenderer.CARET_BORDER_ALPHA, BoxRenderer.THEME_TYPE, int(new_value))
		FILL:
			theme.set_color(BoxRenderer.CARET_FILL, BoxRenderer.THEME_TYPE, Color(new_value, fill.a))
		FILL_ALPHA:
			theme.set_color(BoxRenderer.CARET_FILL, BoxRenderer.THEME_TYPE, Color(fill, new_value / 100.0))
