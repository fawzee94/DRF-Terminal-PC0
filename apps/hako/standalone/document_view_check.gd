extends SceneTree

# godot --headless --path . --script res://standalone/document_view_check.gd
# Folds survive capture → unfold → restore, and a text replace. With a
# FoldMemory, a child folded under a folded parent survives them too.

var failures : int = 0


func _initialize() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.line_folding = true
	root.add_child(code_edit)
	code_edit.text = "a:\n\tb\n\tc\nd:\n\te\nf:\n\tg\n"
	await process_frame
	code_edit.fold_line(0)
	code_edit.fold_line(5)

	var view : Dictionary = DocumentView.capture(code_edit)
	_expect(view.folds == [0, 5], "captured folds %s" % [view.folds])
	code_edit.unfold_all_lines()
	DocumentView.restore(code_edit, view)
	_expect(Array(code_edit.get_folded_lines()) == [0, 5], "restored folds %s" % [code_edit.get_folded_lines()])

	DocumentView.replace_text(code_edit, code_edit.text)
	_expect(Array(code_edit.get_folded_lines()) == [0, 5], "folds after replace %s" % [code_edit.get_folded_lines()])

	# Out-of-range and unfoldable lines are skipped quietly.
	code_edit.unfold_all_lines()
	DocumentView.restore(code_edit, {"folds": [1, 99]})
	_expect(code_edit.get_folded_lines().is_empty(), "bad folds skipped %s" % [code_edit.get_folded_lines()])

	await _check_child_folds()

	print("FAILURES: %d" % failures)
	quit()


func _check_child_folds() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.line_folding = true
	root.add_child(code_edit)
	code_edit.add_child(FoldMemory.new(code_edit))
	code_edit.text = "a:\n\tb:\n\t\tc\n\td\ne:\n\tf\n"
	await process_frame
	code_edit.fold_line(1)
	await process_frame
	code_edit.fold_line(0)
	await process_frame

	var view : Dictionary = DocumentView.capture(code_edit)
	_expect(view.folds == [0, 1], "captured child fold %s" % [view.folds])
	# a session round trip turns the lines into floats
	view = JSON.parse_string(JSON.stringify(view))
	code_edit.text = code_edit.text
	DocumentView.restore(code_edit, view)
	await process_frame
	_expect(Array(code_edit.get_folded_lines()) == [0], "restored parent %s" % [code_edit.get_folded_lines()])
	code_edit.unfold_line(0)
	await process_frame
	await process_frame
	_expect(Array(code_edit.get_folded_lines()) == [1], "child folded after a restore %s" % [code_edit.get_folded_lines()])

	code_edit.fold_line(0)
	await process_frame
	DocumentView.replace_text(code_edit, code_edit.text)
	await process_frame
	code_edit.unfold_line(0)
	await process_frame
	await process_frame
	_expect(Array(code_edit.get_folded_lines()) == [1], "child folded after a text replace %s" % [code_edit.get_folded_lines()])


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
