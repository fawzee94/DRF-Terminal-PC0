class_name RegionKindPragma
extends RegionKind

# overridden built-in virtual methods:

func _init() -> void:
	kind_name = "pragma"
	syntax_type = RegionParser.SyntaxType.REGION_START
	boxes_when_folded = false


# regular methods

func detect(line_data : RegionParser.LineData) -> bool:
	return line_data.is_region_start or line_data.is_region_end


func can_open(line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData) -> bool:
	return line_data.can_fold or line_data.is_folded


func find_end(line_data : RegionParser.LineData, _previous_valid_line : RegionParser.LineData, _previous_line : RegionParser.LineData, _open_region : RegionParser.Region) -> RegionParser.LineData:
	return line_data if line_data.is_region_end else null
