class_name RegionKind
extends RefCounted

# regular variables
var syntax_type : RegionParser.SyntaxType = RegionParser.SyntaxType.UNKNOWN
var kind_name : String = ""
# true: the box holds the region's first line too (comments); false: it
# starts on the line under it, unless the region is folded or one line
var boxes_first_line : bool = false
# false: a folded region of this kind draws no box (pragma)
var boxes_when_folded : bool = true

# regular methods

func detect(_line_data : RegionParser.LineData) -> bool:
	return false


func can_open(_line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData) -> bool:
	return false


func find_end(_line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData, _open_region : RegionParser.Region) -> RegionParser.LineData:
	return null
