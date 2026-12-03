extends SceneTree

# godot --headless --path . --script res://standalone/language_font_check.gd
# A language's own font is set on its files (Theme code font as the
# fallback); "" and files with no language keep the Theme code font.
# Doesn't save: blocks are set in memory only.

var failures : int = 0


func _initialize() -> void:
	var families : Array[String] = FontChoice.system_fonts()
	if families.is_empty():
		print("SKIP no system fonts")
		quit()
		return
	var family : String = families[0]
	var settings : SyntaxSettings = SyntaxSettings.new()
	settings._blocks = SyntaxSettings._filled(SyntaxSettings.defaults())
	settings._blocks[0].font = family
	var delimiters : LanguageDelimiters = LanguageDelimiters.new()
	delimiters.syntax = settings
	var code_edit : CodeEdit = CodeEdit.new()
	root.add_child(code_edit)
	var theme_font : Font = code_edit.get_theme_font("font")

	delimiters.configure(code_edit, "/tmp/a.gd")
	var font : Font = code_edit.get_theme_font("font")
	_expect(font is SystemFont and font.font_names == PackedStringArray([family]), "gd font %s" % [font])
	_expect(font.fallbacks == [theme_font], "fallback isn't the Theme code font")
	delimiters.configure(code_edit, "/tmp/a.gd")
	_expect(code_edit.get_theme_font("font") == font, "same choice rebuilt the font")

	delimiters.configure(code_edit, "/tmp/a.unknown")
	_expect(code_edit.get_theme_font("font") == theme_font, "no-language file kept %s" % [code_edit.get_theme_font("font")])

	settings._blocks[0].font = ""
	delimiters.configure(code_edit, "/tmp/a.gd")
	_expect(code_edit.get_theme_font("font") == theme_font, "Default kept %s" % [code_edit.get_theme_font("font")])

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
