class_name RegionKindCode
extends RegionKind

# overridden built-in virtual methods:

func _init() -> void:
	kind_name = "indent"
	syntax_type = RegionParser.SyntaxType.CODE


# regular methods

func detect(_line_data : RegionParser.LineData) -> bool:
	return true


func can_open(line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData) -> bool:
	return line_data.can_fold or line_data.is_folded


func find_end(line_data : RegionParser.LineData, previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData, open_region : RegionParser.Region) -> RegionParser.LineData:
	if line_data.indent <= open_region.indent:
		return previous_valid_line
	return null
