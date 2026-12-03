extends SceneTree

# godot --headless --path . --script res://addons/bocks/parse_trigger_check.gd
# When the parser runs: a hidden document waits until it's shown, requests
# in one frame run once, resizing never reparses, folding does (also in a
# file that fits on screen), line edits wait for the debounce.

const TEXT : String = "func a():\n\tif x:\n\t\tpass\n"
const LONG_LINE : String = "func a():\n\tif x:\n\t\tvar s = \"%s\"\n\tpass\n"

var failures : int = 0


func _initialize() -> void:
	await _check_parse_when_shown()
	await _check_resize_and_fold()
	await _check_fold_short_file()
	await _check_line_edit()
	await _check_width_after_resize()
	print("FAILURES: %d" % failures)
	quit()


func _check_parse_when_shown() -> void:
	var attachment : BocksAttachment = BocksAttachment.new()
	var code_edits : Array[CodeEdit] = []
	var counts : Array[int] = [0, 0, 0]
	for index : int in 3:
		var code_edit : CodeEdit = _new_code_edit(TEXT)
		# what DocumentManager does on open
		attachment.attach(code_edit, index)
		attachment.editor_parser[code_edit].regions_updated.connect(func() -> void: counts[index] += 1)
		attachment.set_disabled_kinds(code_edit, [])
		attachment.update_current(code_edit)
		code_edits.append(code_edit)
	# only the first stays on screen, like switching to the active document
	code_edits[1].visible = false
	code_edits[2].visible = false
	await process_frame
	await process_frame

	_expect(counts == [1, 0, 0], "visible parsed once, hidden not at all: %s" % [counts])

	code_edits[0].visible = false
	code_edits[1].visible = true
	await process_frame
	_expect(counts == [1, 1, 0], "shown document parses: %s" % [counts])
	_expect(not attachment.editor_renderer[code_edits[1]].regions.is_empty(), "shown document has boxes")
	_free(attachment, code_edits)


func _check_resize_and_fold() -> void:
	var code_edit : CodeEdit = _new_code_edit(TEXT.repeat(200))
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var attachment : BocksAttachment = await _attach(code_edit)
	var count : Array[int] = [0]
	attachment.editor_parser[code_edit].regions_updated.connect(func() -> void: count[0] += 1)

	for i : int in 20:
		code_edit.size = Vector2(500 - i * 10, 400 - i * 5)
		await process_frame
	_expect(count[0] == 0, "20 resize frames, no reparse: %d" % count[0])

	code_edit.fold_line(3)
	await process_frame
	_expect(count[0] == 1, "fold reparses once: %d" % count[0])
	code_edit.unfold_line(3)
	await process_frame
	_expect(count[0] == 2, "unfold reparses once: %d" % count[0])
	_free(attachment, [code_edit])


# no scroll range to change: the fold is seen through the editor's redraw
func _check_fold_short_file() -> void:
	var code_edit : CodeEdit = _new_code_edit(TEXT)
	var attachment : BocksAttachment = await _attach(code_edit)
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	var count : Array[int] = [0]
	attachment.editor_parser[code_edit].regions_updated.connect(func() -> void: count[0] += 1)

	code_edit.fold_line(0)
	await process_frame
	await process_frame
	var region : RegionParser.Region = BoxRenderer.innermost_region_at(renderer.regions, 0)
	_expect(count[0] == 1 and region != null and region.start_line.is_folded, "short file: fold reparses (%d)" % count[0])
	code_edit.unfold_line(0)
	await process_frame
	await process_frame
	region = BoxRenderer.innermost_region_at(renderer.regions, 0)
	_expect(count[0] == 2 and region != null and not region.start_line.is_folded, "short file: unfold reparses (%d)" % count[0])
	_free(attachment, [code_edit])


func _check_line_edit() -> void:
	var code_edit : CodeEdit = _new_code_edit(TEXT.repeat(200))
	var attachment : BocksAttachment = await _attach(code_edit)
	var count : Array[int] = [0]
	attachment.editor_parser[code_edit].regions_updated.connect(func() -> void: count[0] += 1)

	code_edit.set_caret_line(4)
	for i : int in 5:
		code_edit.insert_text_at_caret("\n")
	await process_frame
	_expect(count[0] == 0, "new lines wait for the debounce: %d" % count[0])
	await create_timer(RegionParser.REPARSE_DEBOUNCE_SECONDS * 2).timeout
	_expect(count[0] == 1, "then one reparse: %d" % count[0])
	_free(attachment, [code_edit])


# a line that only wraps after shrinking makes its box reach the edge
func _check_width_after_resize() -> void:
	var code_edit : CodeEdit = _new_code_edit(LONG_LINE % "word ".repeat(12))
	code_edit.size = Vector2(1200, 400)
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var attachment : BocksAttachment = await _attach(code_edit)
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	var region : RegionParser.Region = BoxRenderer.innermost_region_at(renderer.regions, 2)
	var wide : float = renderer._get_region_width(region, 0) if region else -1.0

	code_edit.size = Vector2(300, 400)
	await process_frame
	var narrow : float = renderer._width_cache.get(region, -1.0)
	if narrow < 0.0:
		renderer._get_region_width(region, 0)
		narrow = renderer._width_cache.get(region, -1.0)
	_expect(wide > 0.0 and wide < INF and narrow == INF, "width re-measured after resize: %s -> %s" % [wide, narrow])
	_free(attachment, [code_edit])


func _new_code_edit(text : String) -> CodeEdit:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(500, 400)
	code_edit.line_folding = true
	code_edit.text = text
	root.add_child(code_edit)
	return code_edit


func _attach(code_edit : CodeEdit) -> BocksAttachment:
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	attachment.update_current(code_edit)
	await process_frame
	await process_frame
	return attachment


func _free(attachment : BocksAttachment, code_edits : Array[CodeEdit]) -> void:
	attachment.cleanup_all()
	for code_edit : CodeEdit in code_edits:
		code_edit.queue_free()
	await process_frame


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)
