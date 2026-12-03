class_name ThemeValues
extends RefCounted

# constants
const SETTINGS_PATH : String = "user://theme.cfg"
const SECTION : String = "theme"
const SKIPPED_TYPES : Array[String] = ["Syntax", "Boxes"]
const GUIDE_COLOR : String = "line_length_guideline_color"
const VALUES : Array[Dictionary] = [
	{"id": "text", "label": "Text", "slot": "color"},
	{"id": "accent", "label": "Accent", "slot": "color"},
	{"id": "background", "label": "Background", "slot": "color"},
	{"id": "panel", "label": "Panel", "slot": "color"},
	{"id": "border", "label": "Border", "slot": "color"},
	{"id": "guide_alpha", "label": "Line guide alpha (%)", "slot": "guide_alpha"},
	{"id": "outer_radius", "label": "Outer corners", "slot": "radius"},
	{"id": "inner_radius", "label": "Inner corners", "slot": "radius"},
	{"id": "ui_size", "label": "Text size", "slot": "default_size"},
	{"id": "small_size", "label": "Small text size", "slot": "size"},
	{"id": "code_size", "label": "Code size", "slot": "code_size"},
	{"id": "app_font", "label": "Font", "slot": "app_font"},
	{"id": "code_font", "label": "Code font", "slot": "code_font"},
]

# regular variables
var theme : Theme = ThemeDB.get_project_theme()
var _default_font : Font = theme.default_font
var _defaults : Dictionary[String, Variant] = {}
var _slots : Array[Dictionary] = []
var _config : ConfigFile = ConfigFile.new()

# overridden built-in virtual methods:

func _init() -> void:
	_read_defaults()
	_collect_slots()


# regular methods

func load_saved() -> void:
	_config.load(SETTINGS_PATH)
	for value : Dictionary in VALUES:
		if _config.has_section_key(SECTION, value.id):
			_apply(value, _config.get_value(SECTION, value.id))
	theme.emit_changed()


func current(id : String) -> Variant:
	return _config.get_value(SECTION, id, _defaults[id])


func default(id : String) -> Variant:
	return _defaults[id]


func set_value(id : String, new_value : Variant) -> void:
	_apply(_find(id), new_value)
	_config.set_value(SECTION, id, new_value)
	_config.save(SETTINGS_PATH)
	theme.emit_changed()


func reset(id : String) -> void:
	_apply(_find(id), _defaults[id])
	if _config.has_section_key(SECTION, id):
		_config.erase_section_key(SECTION, id)
	_config.save(SETTINGS_PATH)
	theme.emit_changed()


func reset_all() -> void:
	for value : Dictionary in VALUES:
		_apply(value, _defaults[value.id])
	_config.clear()
	_config.save(SETTINGS_PATH)
	theme.emit_changed()


# private methods

func _read_defaults() -> void:
	var panel : StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer")
	_defaults = {
		"text": theme.get_color("font_color", "Label"),
		"accent": theme.get_color("caret_color", "LineEdit"),
		"background": (theme.get_stylebox("panel", "Panel") as StyleBoxFlat).bg_color,
		"panel": panel.bg_color,
		"border": panel.border_color,
		"guide_alpha": roundi(theme.get_color(GUIDE_COLOR, "CodeEdit").a * 100),
		"outer_radius": panel.corner_radius_top_left,
		"inner_radius": (theme.get_stylebox("hover", "Button") as StyleBoxFlat).corner_radius_top_left,
		"ui_size": theme.default_font_size,
		"small_size": theme.get_font_size("font_size", "SmallButton"),
		"code_size": theme.get_font_size("font_size", "CodeEdit"),
		"app_font": "",
		"code_font": "",
	}


func _collect_slots() -> void:
	_add_slot("default_size", theme.default_font_size, func(v): theme.default_font_size = v)
	_add_slot("app_font", "", func(v): theme.default_font = FontChoice.make(v, _default_font))
	_add_slot("code_font", "", func(v): theme.set_font("font", "CodeEdit", FontChoice.make(v, _default_font)))
	_add_slot("guide_alpha", _defaults.guide_alpha, func(v): theme.set_color(GUIDE_COLOR, "CodeEdit", Color(theme.get_color(GUIDE_COLOR, "CodeEdit"), v / 100.0)))
	var seen : Array[StyleBox] = []
	for type : String in theme.get_type_list():
		if type in SKIPPED_TYPES:
			continue
		for item : String in theme.get_color_list(type):
			# Keeps the colour's current alpha (the guide's is its own value).
			_add_slot("color", theme.get_color(item, type), func(v): theme.set_color(item, type, Color(v, theme.get_color(item, type).a)))
		for item : String in theme.get_font_list(type):
			var variation : FontVariation = theme.get_font(item, type) as FontVariation
			if variation and variation.base_font == _default_font:
				_add_slot("app_font", "", func(v): variation.base_font = FontChoice.make(v, _default_font))
		for item : String in theme.get_font_size_list(type):
			var slot : String = "code_size" if type == "CodeEdit" else "size"
			_add_slot(slot, theme.get_font_size(item, type), func(v): theme.set_font_size(item, type, v))
		for item : String in theme.get_stylebox_list(type):
			var box : StyleBoxFlat = theme.get_stylebox(item, type) as StyleBoxFlat
			if box == null or box in seen:
				continue
			seen.append(box)
			_add_slot("color", box.bg_color, func(v): box.bg_color = v)
			_add_slot("color", box.border_color, func(v): box.border_color = v)
			# square corners stay square (the sidebar's inner corners); a box
			# is matched by its first round corner
			var round_corners : Array = range(4).filter(func(corner : int) -> bool: return box.get_corner_radius(corner) > 0)
			var radius : int = box.get_corner_radius(round_corners[0]) if round_corners else 0
			_add_slot("radius", radius, _set_corners.bind(box, round_corners))


func _set_corners(radius : float, box : StyleBoxFlat, corners : Array) -> void:
	for corner : int in corners:
		box.set_corner_radius(corner, roundi(radius))


func _add_slot(slot : String, original : Variant, apply : Callable) -> void:
	_slots.append({"slot": slot, "original": original, "apply": apply})


# Quiet while writing: each stylebox / font write would otherwise refresh
# every control. Callers announce one theme change when they're done.
func _apply(value : Dictionary, new_value : Variant) -> void:
	var original : Variant = _defaults[value.id]
	var was_quiet : bool = theme.is_blocking_signals()
	theme.set_block_signals(true)
	for slot : Dictionary in _slots:
		if slot.slot == value.slot and _matches(slot.original, original):
			slot.apply.call(_keep_alpha(slot.original, new_value))
	theme.set_block_signals(was_quiet)


func _matches(a : Variant, b : Variant) -> bool:
	if a is Color:
		return is_equal_approx(a.r, b.r) and is_equal_approx(a.g, b.g) and is_equal_approx(a.b, b.b)
	return a == b


func _keep_alpha(original : Variant, new_value : Variant) -> Variant:
	if original is Color:
		return Color(new_value, original.a)
	return new_value


func _find(id : String) -> Dictionary:
	for value : Dictionary in VALUES:
		if value.id == id:
			return value
	return {}
