extends SceneTree

# godot --headless --path . --script res://standalone/print_page_check.gd
# PrintPage: the CodeEdit's text as a page in its own look. HTML-unsafe
# characters escaped, syntax colours as coloured spans cut where Godot's
# highlighter changes colour, right-aligned line numbers, the editor's
# colours / font / size / tab width, the title, and the print dialog
# opened on load. A light page (the default): white, every colour darkened
# to at most 45 % lightness with its hue kept; dark colours untouched.
# (Opening the browser isn't checked: it would open one.)

var failures : int = 0


func _initialize() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	var highlighter : CodeHighlighter = CodeHighlighter.new()
	highlighter.add_keyword_color("func", Color(1, 0, 0))
	code_edit.syntax_highlighter = highlighter
	code_edit.indent_size = 3
	var lines : PackedStringArray = ["func a():", "\tif x < 1 && y > 2:"]
	for i : int in 8:
		lines.append("pass")
	code_edit.text = "\n".join(lines)
	root.add_child(code_edit)
	await process_frame

	# the dark page: the editor's own look
	var page : String = PrintPage.html(code_edit, "my <file>.gd", true)
	_expect(page.contains("<title>my &lt;file&gt;.gd</title>"), "the title, escaped")
	# the highlighter colours every stretch (symbols too): each its own span
	_expect(page.contains('<span style="color:#ff0000">func</span>'), "a keyword in its colour")
	_expect(page.contains("\t<span") and page.contains("&lt; 1 &amp;&amp; ") and page.contains("&gt; 2:"), "<, > and & escaped, tabs kept")
	_expect(page.contains('<span class="n"> 1</span>') and page.contains('<span class="n">10</span>'), "line numbers right-aligned to the widest")
	_expect(page.contains("tab-size: 3;"), "the editor's tab width")
	_expect(page.contains("font-size: %dpx" % code_edit.get_theme_font_size("font_size")) and page.contains('font-family: "%s"' % code_edit.get_theme_font("font").get_font_name()), "the editor's font and size")
	_expect(page.contains("color: #%s;" % code_edit.get_theme_color("font_color").to_html(false)), "the editor's text colour")
	_expect(page.contains("print-color-adjust: exact"), "colours kept in print / PDF")
	_expect(page.contains('addEventListener("load", () => print())'), "opens the print dialog on load")
	_expect(not page.contains("{lines}") and not page.contains("{title}"), "every placeholder filled")

	# the light page (the default): white, colours readable on it
	var light : String = PrintPage.html(code_edit, "light")
	var text_colour : Color = code_edit.get_theme_color("font_color")
	_expect(light.contains("background: #ffffff;"), "light page: white")
	_expect(light.contains("color: #%s;" % PrintPage.on_paper(text_colour).to_html(false)) and not light.contains("color: #%s;" % text_colour.to_html(false)), "light page: the text darkened")
	_expect(light.contains('<span style="color:#%s">func</span>' % PrintPage.on_paper(Color(1, 0, 0)).to_html(false)), "light page: the keyword darkened")
	var pale : Color = Color("#cdd6f4")
	var inked : Color = PrintPage.on_paper(pale)
	_expect(inked.ok_hsl_l <= PrintPage.PAPER_MAX_LIGHTNESS + 0.001 and absf(inked.ok_hsl_h - pale.ok_hsl_h) < 0.01, "on paper: darker, same hue (%.2f → %.2f)" % [pale.ok_hsl_l, inked.ok_hsl_l])
	var navy : Color = Color("#1e2a5a")
	_expect(PrintPage.on_paper(navy).is_equal_approx(navy), "on paper: a dark colour untouched")

	code_edit.syntax_highlighter = null
	_expect(PrintPage.html(code_edit, "plain").contains('<span class="n"> 1</span>func a():'), "no highlighter: plain text")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
