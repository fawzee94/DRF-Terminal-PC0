class_name FoldMemory
extends Node

# Remembers the lines folded in one CodeEdit, also the ones hidden under a
# folded parent (Godot forgets those). Unfolding a parent folds its
# remembered children again. Lives as a child of the CodeEdit it's given.

# regular variables
var code_edit : CodeEdit
# folded lines, shown or hidden, sorted
var _remembered : Array[int] = []
# Godot's folded lines at the last sync: tells "you unfolded it" (it was
# folded) from "its parent opened" (it was hidden)
var _last_folded : Array[int] = []
# visible line count at the last redraw: only a change can mean a fold
var _visible_lines_seen : int = -1

# static methods

# the FoldMemory under a CodeEdit, or null
static func of(editor : CodeEdit) -> FoldMemory:
	for child : Node in editor.get_children():
		if child is FoldMemory:
			return child
	return null

# overridden built-in virtual methods:

func _init(editor : CodeEdit) -> void:
	code_edit = editor
	code_edit.draw.connect(_on_editor_drawn)
	code_edit.lines_edited_from.connect(_on_lines_edited_from)


# regular methods

# synced first: a fold made this frame isn't seen until the frame ends
func lines() -> Array[int]:
	_sync()
	return _remembered.duplicate()


# folds the lines on fresh text, innermost first so a parent never hides
# a line before it's folded
func restore(folds : Array[int]) -> void:
	_remembered = []
	var sorted : Array[int] = folds.duplicate()
	sorted.sort()
	sorted.reverse()
	for line : int in sorted:
		if line < code_edit.get_line_count() and code_edit.can_fold_line(line):
			code_edit.fold_line(line)
			_remembered.push_front(line)
	_last_folded = code_edit.get_folded_lines()


# signal firing

# CodeEdit has no fold signal; a fold redraws it and changes the visible
# line count. Synced after the frame: folds made during a redraw wouldn't
# redraw the editor again, so the boxes would miss them
func _on_editor_drawn() -> void:
	if code_edit.get_total_visible_line_count() == _visible_lines_seen:
		return
	_visible_lines_seen = code_edit.get_total_visible_line_count()
	_sync.call_deferred()


# from < to: lines added after from; from > to: lines (to, from] removed
func _on_lines_edited_from(from_line : int, to_line : int) -> void:
	_remembered = _shifted(_remembered, from_line, to_line)
	_last_folded = _shifted(_last_folded, from_line, to_line)


# private methods

func _sync() -> void:
	var folded : Array[int] = code_edit.get_folded_lines()
	var kept : Array[int] = []
	var to_refold : Array[int] = []
	for line : int in _remembered:
		if line >= code_edit.get_line_count():
			continue
		if line in folded or _is_hidden(line):
			kept.append(line)
		elif not line in _last_folded and code_edit.can_fold_line(line):
			# was hidden, its parent just opened
			to_refold.append(line)
	for line : int in folded:
		if not line in kept:
			kept.append(line)
	# innermost first, so a revealed grandchild folds before its parent
	to_refold.reverse()
	for line : int in to_refold:
		if _refold(line):
			kept.append(line)
	kept.sort()
	_remembered = kept
	_last_folded = code_edit.get_folded_lines()
	_visible_lines_seen = code_edit.get_total_visible_line_count()


# folds a revealed child again; false (left open) when the caret is in it
func _refold(line : int) -> bool:
	var caret_line : int = code_edit.get_caret_line()
	var caret_column : int = code_edit.get_caret_column()
	code_edit.fold_line(line)
	# folding moves a caret that was inside up to the fold line
	if code_edit.get_caret_line() == caret_line:
		return true
	code_edit.unfold_line(line)
	code_edit.set_caret_line(caret_line, false)
	code_edit.set_caret_column(caret_column, false)
	return false


func _is_hidden(line : int) -> bool:
	return code_edit.get_visible_line_count_in_range(line, line) == 0


# pure: the lines moved by an edit, removed ones left out
func _shifted(lines_before : Array[int], from_line : int, to_line : int) -> Array[int]:
	var moved : Array[int] = []
	for line : int in lines_before:
		if line <= mini(from_line, to_line):
			moved.append(line)
		elif line > from_line:
			moved.append(line + to_line - from_line)
	return moved
