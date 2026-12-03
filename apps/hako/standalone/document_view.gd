class_name DocumentView
extends RefCounted

# static methods

static func capture(code_edit : CodeEdit) -> Dictionary:
	return {
		"scroll": code_edit.scroll_vertical,
		"line": code_edit.get_caret_line(),
		"column": code_edit.get_caret_column(),
		"folds": _folds(code_edit),
	}


static func restore(code_edit : CodeEdit, view : Dictionary) -> void:
	code_edit.set_caret_line(int(view.get("line", 0)), false)
	code_edit.set_caret_column(int(view.get("column", 0)), false)
	# Fold before scrolling: folding changes how far the view can scroll.
	_restore_folds(code_edit, view.get("folds", []))
	code_edit.scroll_vertical = view.get("scroll", 0.0)


static func replace_text(code_edit : CodeEdit, text : String) -> void:
	var view : Dictionary = capture(code_edit)
	code_edit.text = text
	restore(code_edit, view)


# private methods

# FoldMemory's list when there is one: it holds child folds hidden under
# a folded parent, which Godot's own list leaves out
static func _folds(code_edit : CodeEdit) -> Array:
	var memory : FoldMemory = FoldMemory.of(code_edit)
	return memory.lines() if memory else Array(code_edit.get_folded_lines())


# JSON gives the lines back as floats
static func _restore_folds(code_edit : CodeEdit, folds : Array) -> void:
	var lines : Array[int] = []
	for line : Variant in folds:
		lines.append(int(line))
	var memory : FoldMemory = FoldMemory.of(code_edit)
	if memory:
		memory.restore(lines)
		return
	for line : int in lines:
		if line < code_edit.get_line_count():
			code_edit.fold_line(line)
