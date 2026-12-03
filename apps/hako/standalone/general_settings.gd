class_name GeneralSettings
extends RefCounted

# constants
const SETTINGS_PATH : String = "user://general.cfg"
const SECTION : String = "general"
const DEFAULTS : Dictionary[String, Variant] = {
	"draw_scrollbar": false,
	"draw_minimap": true,
	"minimap_width": 50,
	"line_numbers": true,
	"fold_gutter": true,
	"draw_spaces": true,
	"draw_tabs": true,
	"wrap_text": true,
	"region_start": "+",
	"region_end": "-",
	"middle_mouse_paste": true,
	"match_brackets": true,
	"indent_use_spaces": false,
	"indent_size": 4,
	"line_guide": 80,
	"line_guide_visible": true,
	"auto_reload": true,
	"sidebar_right": false,
	"toolbar_top": false,
	"print_dark": false,
}

# regular variables
var _config : ConfigFile = ConfigFile.new()

# regular methods

func load() -> void:
	_config = ConfigFile.new()
	_config.load(SETTINGS_PATH)


func get_value(id : String) -> Variant:
	return _config.get_value(SECTION, id, DEFAULTS[id])


func set_value(id : String, value : Variant) -> void:
	_config.set_value(SECTION, id, value)
	_config.save(SETTINGS_PATH)


func apply(code_edit : CodeEdit) -> void:
	code_edit.get_v_scroll_bar().visibility_layer = 1 if get_value("draw_scrollbar") else 0
	code_edit.minimap_draw = get_value("draw_minimap")
	code_edit.minimap_width = get_value("minimap_width")
	code_edit.gutters_draw_line_numbers = get_value("line_numbers")
	code_edit.gutters_draw_fold_gutter = get_value("fold_gutter")
	code_edit.draw_spaces = get_value("draw_spaces")
	code_edit.draw_tabs = get_value("draw_tabs")
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY if get_value("wrap_text") else TextEdit.LINE_WRAPPING_NONE
	code_edit.middle_mouse_paste_enabled = get_value("middle_mouse_paste")
	code_edit.auto_brace_completion_highlight_matching = get_value("match_brackets")
	code_edit.indent_size = get_value("indent_size")
	# Hidden by the toggle or a 0 column; the column is kept either way.
	var show_guide : bool = get_value("line_guide_visible") and get_value("line_guide") > 0
	code_edit.line_length_guidelines = [get_value("line_guide")] if show_guide else []
	_apply_region_tags(code_edit)


# private methods

func _apply_region_tags(code_edit : CodeEdit) -> void:
	var start : String = get_value("region_start")
	var end : String = get_value("region_end")
	if start.is_empty() or end.is_empty():
		return
	code_edit.set_code_region_tags(start, end)
