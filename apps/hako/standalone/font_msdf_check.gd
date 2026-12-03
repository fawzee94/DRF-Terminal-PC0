extends SceneTree

# godot --headless --path . --script res://standalone/font_msdf_check.gd
# Every font is drawn from a multichannel signed distance field, so text
# stays sharp when a button scales (PointerFeel's lift and squish): the
# bundled fonts (their imports) and the fonts FontChoice makes (a system
# font or a file).

const BUNDLED : Array[String] = [
	"res://standalone/fonts/DepartureMonoNerdFontMono-Regular.otf",
	"res://standalone/fonts/unifont.otf",
	"res://standalone/fonts/unifont_upper.otf",
]

var failures : int = 0


func _initialize() -> void:
	for path : String in BUNDLED:
		var font : FontFile = load(path)
		_expect(font.multichannel_signed_distance_field, "%s imported with MSDF" % path.get_file())

	var fallback : Font = load(BUNDLED[0])
	var from_file : Font = FontChoice.make(ProjectSettings.globalize_path(BUNDLED[0]), fallback)
	_expect(from_file != fallback and from_file.multichannel_signed_distance_field, "a picked font file: MSDF")
	var families : Array[String] = FontChoice.system_fonts()
	if not families.is_empty():
		var system : Font = FontChoice.make(families[0], fallback)
		_expect(system is SystemFont and system.multichannel_signed_distance_field, "a picked system font (%s): MSDF" % families[0])

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
