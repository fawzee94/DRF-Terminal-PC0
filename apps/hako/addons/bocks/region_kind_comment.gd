class_name RegionKindComment
extends RegionKind

# overridden built-in virtual methods:

func _init() -> void:
	kind_name = "comment"
	syntax_type = RegionParser.SyntaxType.COMMENT
	boxes_first_line = true


# regular methods

func detect(line_data : RegionParser.LineData) -> bool:
	return line_data.is_comment


func can_open(_line_data : RegionParser.LineData, previous_valid_line : RegionParser.LineData, previous_line : RegionParser.LineData) -> bool:
	return _is_single_line_comment(previous_valid_line, previous_line)


func find_end(line_data : RegionParser.LineData, previous_valid_line : RegionParser.LineData, previous_line : RegionParser.LineData, _open_region : RegionParser.Region) -> RegionParser.LineData:
	if line_data.type != RegionParser.SyntaxType.COMMENT or previous_line.is_empty:
		return previous_valid_line
	return null


# private methods

func _is_single_line_comment(previous_valid_line : RegionParser.LineData, previous_line : RegionParser.LineData) -> bool:
	if not previous_valid_line or previous_valid_line.type != RegionParser.SyntaxType.COMMENT or previous_line.is_empty:
		return true
	return false
