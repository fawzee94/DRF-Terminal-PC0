class_name FontChoice
extends RefCounted

# static methods

static func system_fonts() -> Array[String]:
	var names : Array[String] = []
	names.assign(OS.get_system_fonts())
	names.sort()
	return names


static func is_available(choice : String) -> bool:
	if choice.is_absolute_path():
		return FileAccess.file_exists(choice)
	return choice in OS.get_system_fonts()


static func make(choice : String, fallback : Font) -> Font:
	if choice.is_empty() or not is_available(choice):
		return fallback
	var font : Font
	if choice.is_absolute_path():
		font = FontFile.new()
		font.load_dynamic_font(choice)
	else:
		font = SystemFont.new()
		font.font_names = [choice]
	# Missing glyphs go down the bundled fallback chain (DepartureMono,
	# then Unifont); searching system fonts per glyph is very slow.
	font.allow_system_fallback = false
	# drawn from a distance field: sharp when scaled (hover lift, squish)
	font.multichannel_signed_distance_field = true
	font.fallbacks = [fallback]
	return font
