class_name FindReplace
extends RefCounted

# regular variables
var code_edit : CodeEdit

# regular methods

func find_next(text : String, flags : int, backwards : bool = false) -> bool:
	if text.is_empty() or not is_instance_valid(code_edit):
		return false

	var from : Vector2i = _search_start(backwards)
	var found : Vector2i = _previous_match(text, flags, from) if backwards else code_edit.search(text, flags, from.y, from.x)
	if found.x == -1:
		return false

	code_edit.select(found.y, found.x, found.y, found.x + text.length())
	code_edit.set_caret_line(found.y)
	code_edit.set_caret_column(found.x + text.length())
	code_edit.center_viewport_to_caret()
	return true


func replace(text : String, with : String, flags : int) -> bool:
	if not is_instance_valid(code_edit):
		return false
	if _selection_matches(text, flags):
		code_edit.insert_text_at_caret(with)
	return find_next(text, flags)


func replace_all(text : String, with : String, flags : int) -> int:
	if text.is_empty() or not is_instance_valid(code_edit):
		return 0

	var count : int = 0
	var last : Vector2i = Vector2i.ZERO
	code_edit.begin_complex_operation()
	var found : Vector2i = code_edit.search(text, flags, 0, 0)
	while found.x != -1 and (count == 0 or not _is_after(last, found)):
		code_edit.remove_text(found.y, found.x, found.y, found.x + text.length())
		code_edit.insert_text(with, found.y, found.x)
		last = Vector2i(found.x + with.length(), found.y)
		count += 1
		found = code_edit.search(text, flags, last.y, last.x)
	code_edit.end_complex_operation()
	return count


func match_position(text : String, flags : int) -> Vector2i:
	if text.is_empty() or not is_instance_valid(code_edit):
		return Vector2i.ZERO
	var matches : Array[Vector2i] = _all_matches(text, flags)
	var current : int = 0
	if _selection_matches(text, flags):
		var start : Vector2i = Vector2i(code_edit.get_selection_from_column(), code_edit.get_selection_from_line())
		current = matches.find(start) + 1
	return Vector2i(current, matches.size())


# private methods

func _search_start(backwards : bool) -> Vector2i:
	if not code_edit.has_selection():
		return Vector2i(code_edit.get_caret_column(), code_edit.get_caret_line())
	if backwards:
		return Vector2i(code_edit.get_selection_from_column(), code_edit.get_selection_from_line())
	return Vector2i(code_edit.get_selection_to_column(), code_edit.get_selection_to_line())


# ponytail: walks every match (Godot's SEARCH_BACKWARDS misses some), fine below huge files
func _previous_match(text : String, flags : int, before : Vector2i) -> Vector2i:
	var matches : Array[Vector2i] = _all_matches(text, flags)
	for index : int in range(matches.size() - 1, -1, -1):
		if _is_after(before, matches[index]):
			return matches[index]
	return matches.back() if not matches.is_empty() else Vector2i(-1, -1)


func _all_matches(text : String, flags : int) -> Array[Vector2i]:
	var matches : Array[Vector2i] = []
	var found : Vector2i = code_edit.search(text, flags, 0, 0)
	while found.x != -1 and (matches.is_empty() or _is_after(found, matches.back())):
		matches.append(found)
		found = code_edit.search(text, flags, found.y, found.x + 1)
	return matches


func _selection_matches(text : String, flags : int) -> bool:
	if not code_edit.has_selection():
		return false
	var selected : String = code_edit.get_selected_text()
	if flags & TextEdit.SEARCH_MATCH_CASE:
		return selected == text
	return selected.to_lower() == text.to_lower()


func _is_after(a : Vector2i, b : Vector2i) -> bool:
	return a.y > b.y or (a.y == b.y and a.x > b.x)
