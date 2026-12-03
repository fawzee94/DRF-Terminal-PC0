extends SceneTree

# godot --headless --path . --script res://standalone/document_tools_check.gd
# Fold all / Unfold all / Strip trailing spaces on the active document.
# Unfold all leaves nothing folded, also children hidden under a parent
# (FoldMemory would fold them again). Strip removes spaces and tabs at
# line ends, keeps the caret, is one undo step, and leaves a clean
# document unedited. Builds a CodeEdit like DocumentManager does but
# opens no file: the session isn't touched.

const PATH : String = "/tmp/document_tools_check.gd"
const CODE : String = "func a():\n\tpass\n\tif true:\n\t\tpass\n\nfunc b():\n\tpass\n"

var failures : int = 0


func _initialize() -> void:
	_expect(DocumentManager.strip_trailing_text("a  \nb\t\n  c \t\nd") == "a\nb\n  c\nd", "strip: line ends only, indentation kept")
	_expect(DocumentManager.strip_trailing_text("") == "" and DocumentManager.strip_trailing_text("x\n") == "x\n", "strip: empty and clean text unchanged")

	var area : Control = Control.new()
	root.add_child(area)
	var manager : DocumentManager = DocumentManager.new(area)
	var code_edit : CodeEdit = manager._build_code_edit()
	area.add_child(code_edit)
	code_edit.visible = true
	code_edit.size = Vector2(600, 400)
	code_edit.text = CODE
	manager.code_edits[PATH] = code_edit
	manager.active_path = PATH
	await process_frame

	manager.fold_all()
	await process_frame
	_expect(code_edit.is_line_folded(0) and code_edit.is_line_folded(5), "fold all: every block folded: %s" % [code_edit.get_folded_lines()])

	# a child folded under a folded parent: unfold all opens both for good
	manager.unfold_all()
	code_edit.fold_line(2)
	# the memory sees a fold after the frame: the child first, then its parent
	await process_frame
	code_edit.fold_line(0)
	await process_frame
	await process_frame
	manager.unfold_all()
	await process_frame
	await process_frame
	_expect(code_edit.get_folded_lines().is_empty(), "unfold all: nothing folded, no child folded again: %s" % [code_edit.get_folded_lines()])
	_expect(FoldMemory.of(code_edit).lines().is_empty(), "unfold all: the fold memory is empty too")

	code_edit.text = "a = 1  \n\tb = 2\t\nc = 3"
	code_edit.clear_undo_history()
	code_edit.set_caret_line(1)
	code_edit.set_caret_column(3)
	manager.strip_trailing()
	_expect(code_edit.text == "a = 1\n\tb = 2\nc = 3", "strip: trailing spaces and tabs gone: %s" % code_edit.text.c_escape())
	_expect(code_edit.get_caret_line() == 1 and code_edit.get_caret_column() == 3, "strip: caret kept")
	code_edit.undo()
	_expect(code_edit.text == "a = 1  \n\tb = 2\t\nc = 3", "strip: one undo brings it back")
	code_edit.text = "clean\n"
	code_edit.clear_undo_history()
	manager.strip_trailing()
	_expect(not code_edit.has_undo(), "strip on a clean document: no edit")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
