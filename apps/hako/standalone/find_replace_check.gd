extends SceneTree

# godot --headless --script res://standalone/find_replace_check.gd

func _init() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	root.add_child(code_edit)
	var find : FindReplace = FindReplace.new()
	find.code_edit = code_edit
	var case : int = TextEdit.SEARCH_MATCH_CASE
	var word : int = TextEdit.SEARCH_WHOLE_WORDS

	code_edit.text = "cat Cat\ncatalog cat"
	assert(find.find_next("cat", 0))
	assert(code_edit.get_caret_line() == 0 and code_edit.get_selection_from_column() == 0)
	assert(find.find_next("cat", 0))
	assert(code_edit.get_selection_from_column() == 4)
	assert(find.find_next("cat", case))
	assert(code_edit.get_caret_line() == 1 and code_edit.get_selection_from_column() == 0)
	assert(find.find_next("cat", case | word))
	assert(code_edit.get_caret_line() == 1 and code_edit.get_selection_from_column() == 8)
	assert(find.find_next("cat", case | word))
	assert(code_edit.get_caret_line() == 0 and code_edit.get_selection_from_column() == 0, "wraps")
	assert(find.find_next("cat", case | word, true))
	assert(code_edit.get_caret_line() == 1 and code_edit.get_selection_from_column() == 8, "backwards wraps")
	code_edit.deselect()
	code_edit.set_caret_line(1)
	code_edit.set_caret_column(4)
	assert(find.find_next("cat", case | word, true))
	assert(code_edit.get_caret_line() == 0 and code_edit.get_selection_from_column() == 0, "backwards from mid line")
	assert(find.match_position("cat", case | word) == Vector2i(1, 2))
	code_edit.deselect()
	assert(find.match_position("cat", case | word) == Vector2i(0, 2))
	assert(find.match_position("dog", 0) == Vector2i(0, 0))
	assert(not find.find_next("dog", 0))
	find.find_next("cat", case | word)

	assert(find.replace("cat", "dog", case | word))
	assert(code_edit.text == "cat Cat\ncatalog dog")

	code_edit.text = "a a a"
	code_edit.clear_undo_history()
	assert(find.replace_all("a", "aa", 0) == 3)
	assert(code_edit.text == "aa aa aa")
	code_edit.undo()
	assert(code_edit.text == "a a a", "one undo step")

	print("find_replace_check: all passed")
	quit()
