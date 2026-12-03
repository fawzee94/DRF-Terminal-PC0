class_name RegionKindBrace
extends RegionKind

# overridden built-in virtual methods:

func _init() -> void:
	kind_name = "brace"
	syntax_type = RegionParser.SyntaxType.CODE


# regular methods

func detect(line_data : RegionParser.LineData) -> bool:
	return line_data.trailing_brace_open


func can_open(line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData) -> bool:
	return line_data.trailing_brace_open


func find_end(line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData, _open_region : RegionParser.Region) -> RegionParser.LineData:
	# a line can carry more than one unmatched close (e.g. "}}" or "}, {" in
	# JSON) - the main loop retests the same line against each remaining
	# open region in turn, so hand out one close per call instead of
	# matching every level with the same count
	if line_data.brace_closes_consumed < line_data.unmatched_close_count:
		line_data.brace_closes_consumed += 1
		return line_data
	return null
