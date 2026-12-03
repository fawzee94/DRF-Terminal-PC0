extends SceneTree

# godot --headless --path . --script res://standalone/fold_memory_check.gd
# FoldMemory keeps child folds under a folded parent: unfolding the parent
# folds them again (not one holding the caret), the session list holds
# them, line edits move them. Bare CodeEdit: writes no user files.

const TEXT : String = "func a():\n\tif x:\n\t\tif y:\n\t\t\tpass\n\t\tpass\n\tvar v = 1\n\tif z:\n\t\tpass\n"

var failures : int = 0


func _initialize() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(600, 400)
	code_edit.line_folding = true
	code_edit.text = TEXT
	root.add_child(code_edit)
	var memory : FoldMemory = FoldMemory.new(code_edit)
	code_edit.add_child(memory)
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	attachment.update_current(code_edit)
	_expect(FoldMemory.of(code_edit) == memory, "of() finds it")
	await _frames()

	# child, grandchild and parent folded; Godot only reports the parent
	code_edit.fold_line(2)
	await _frames()
	code_edit.fold_line(1)
	await _frames()
	code_edit.fold_line(0)
	await _frames()
	_expect(code_edit.get_folded_lines() == [0], "Godot reports %s" % [code_edit.get_folded_lines()])
	_expect(memory.lines() == [0, 1, 2], "remembered %s" % [memory.lines()])

	code_edit.unfold_line(0)
	await _frames()
	_expect(code_edit.get_folded_lines() == [1], "unfold parent: child folded again %s" % [code_edit.get_folded_lines()])
	var child_box : RegionParser.Region = BoxRenderer.innermost_region_at(attachment.editor_renderer[code_edit].regions, 1)
	_expect(child_box != null and child_box.start_line.is_folded, "the boxes see the child folded again")
	code_edit.unfold_line(1)
	await _frames()
	_expect(code_edit.get_folded_lines() == [2], "unfold child: grandchild folded again %s" % [code_edit.get_folded_lines()])
	code_edit.unfold_line(2)
	await _frames()
	_expect(memory.lines().is_empty(), "all unfolded by hand: forgotten %s" % [memory.lines()])

	# the caret inside a child: it stays open and is forgotten
	code_edit.fold_line(6)
	await _frames()
	code_edit.fold_line(0)
	await _frames()
	code_edit.set_caret_line(7)
	code_edit.unfold_line(0)
	await _frames()
	_expect(code_edit.get_folded_lines().is_empty() and code_edit.get_caret_line() == 7, "caret child left open: %s, caret %d" % [code_edit.get_folded_lines(), code_edit.get_caret_line()])
	_expect(memory.lines().is_empty(), "caret child forgotten %s" % [memory.lines()])

	# lines added above move the memory, a deleted block drops its fold
	code_edit.set_caret_line(0)
	code_edit.fold_line(6)
	await _frames()
	code_edit.fold_line(0)
	await _frames()
	code_edit.set_caret_line(0)
	code_edit.set_caret_column(0)
	code_edit.insert_text_at_caret("# top\n")
	await _frames()
	_expect(memory.lines() == [1, 7], "moved down %s" % [memory.lines()])
	code_edit.unfold_line(1)
	await _frames()
	_expect(code_edit.get_folded_lines() == [7], "moved child folded again %s" % [code_edit.get_folded_lines()])
	code_edit.unfold_line(7)
	code_edit.select(6, 0, 9, 0)
	code_edit.delete_selection()
	await _frames()
	_expect(memory.lines().is_empty(), "deleted block forgotten %s" % [memory.lines()])

	# restore: innermost first, so the hidden child is kept
	code_edit.text = TEXT
	memory.restore([0, 1, 2])
	await _frames()
	_expect(code_edit.get_folded_lines() == [0] and memory.lines() == [0, 1, 2], "restored %s, remembered %s" % [code_edit.get_folded_lines(), memory.lines()])
	code_edit.unfold_line(0)
	await _frames()
	_expect(code_edit.get_folded_lines() == [1], "restored child folded again %s" % [code_edit.get_folded_lines()])

	print("FAILURES: %d" % failures)
	quit()


func _frames() -> void:
	await process_frame
	await process_frame


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
