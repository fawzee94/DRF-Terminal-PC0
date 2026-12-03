class_name PrintPage
extends RefCounted

# A CodeEdit's text as a web page in its own look (background, text and
# syntax colours, line numbers, font and size) that opens the browser's
# print dialog when it loads: Godot can't print, a browser can, and it
# makes PDFs. A light page (the default) is white, every colour darkened
# to read on it; a dark page is the editor's own. Folded lines print
# open; boxes aren't drawn.

# constants
const PAPER : Color = Color.WHITE
# on paper no colour is lighter than this (OKHSL lightness), hue kept
const PAPER_MAX_LIGHTNESS : float = 0.45
const TEMPLATE : String = """<!doctype html>
<html><head><meta charset="utf-8"><title>{title}</title>
<style>
@page { margin: 0; }
* { print-color-adjust: exact; -webkit-print-color-adjust: exact; }
html, body { margin: 0; background: {background}; color: {text}; }
pre { margin: 0; padding: 12mm; font-family: "{font}", monospace; font-size: {size}px; tab-size: {tab}; white-space: pre-wrap; }
.n { color: {numbers}; padding-right: 1.5em; user-select: none; }
</style>
<script>addEventListener("load", () => print());</script>
</head><body><pre>{lines}</pre></body></html>
"""

# static methods

# pure: a colour made for a dark background, readable on white
static func on_paper(colour : Color) -> Color:
	var darker : Color = colour
	darker.ok_hsl_l = minf(colour.ok_hsl_l, PAPER_MAX_LIGHTNESS)
	return darker


static func html(code_edit : CodeEdit, title : String, dark : bool = false) -> String:
	var paint : Callable = func(colour : Color) -> String: return _css(colour if dark else on_paper(colour))
	var width : int = str(code_edit.get_line_count()).length()
	var rows : PackedStringArray = []
	for line : int in code_edit.get_line_count():
		rows.append('<span class="n">%s</span>%s' % [str(line + 1).lpad(width), _coloured_line(code_edit, line, paint)])
	return TEMPLATE.format({
		"title": _escaped(title),
		"background": _css(_background(code_edit) if dark else PAPER),
		"text": paint.call(code_edit.get_theme_color("font_color")),
		"numbers": paint.call(code_edit.get_theme_color("line_number_color")),
		"font": code_edit.get_theme_font("font").get_font_name(),
		"size": code_edit.get_theme_font_size("font_size"),
		"tab": code_edit.indent_size,
		"lines": "\n".join(rows),
	})


# the line cut where its syntax colour changes: Godot's highlighter gives
# each colour's first column, it lasts until the next one
# paint: a colour to its CSS, for the page's background
static func _coloured_line(code_edit : CodeEdit, line : int, paint : Callable) -> String:
	var text : String = code_edit.get_line(line)
	var colours : Dictionary = code_edit.syntax_highlighter.get_line_syntax_highlighting(line) if code_edit.syntax_highlighter else {}
	var starts : Array = colours.keys()
	starts.sort()
	if starts.is_empty() or starts[0] > 0:
		starts.push_front(0)
	var html_line : String = ""
	for index : int in starts.size():
		var start : int = starts[index]
		var end : int = starts[index + 1] if index + 1 < starts.size() else text.length()
		var piece : String = _escaped(text.substr(start, end - start))
		if colours.has(start):
			html_line += '<span style="color:%s">%s</span>' % [paint.call(colours[start].color), piece]
		else:
			html_line += piece
	return html_line


static func _background(code_edit : CodeEdit) -> Color:
	var box : StyleBoxFlat = code_edit.get_theme_stylebox("normal") as StyleBoxFlat
	return box.bg_color if box else code_edit.get_theme_color("background_color")


static func _css(colour : Color) -> String:
	return "#" + colour.to_html(false)


static func _escaped(text : String) -> String:
	return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
