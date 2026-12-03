extends SceneTree

# godot --headless --path . --script res://addons/bocks/caret_box_check.gd
# The innermost box around the caret fades in to the caret fill and a
# stronger border; moving to another box crossfades. A folded pragma draws
# no box: the caret on it lights the box around it.

const TEXT : String = "func a():\n\tif x:\n\t\tpass\n\t\tpass\n\tvar y = 1\nvar z = 2\n"
const PRAGMA_TEXT : String = "func a():\n\t#region r\n\tvar b = 1\n\t#endregion\n\tif x:\n\t\tpass\n\tpass\n"

var failures : int = 0


func _initialize() -> void:
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.size = Vector2(500, 400)
	code_edit.line_folding = true
	code_edit.text = TEXT
	root.add_child(code_edit)
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	await process_frame
	attachment.update_current(code_edit)
	await process_frame
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]
	renderer.update_boxes()
	if renderer.regions.is_empty():
		print("FAIL no regions parsed")
		quit()
		return

	_expect(await _caret_box(renderer, code_edit, 2) == [1, 3], "inside the if: the if box")
	_expect(await _caret_box(renderer, code_edit, 1) == [1, 3], "on the if's first line: the if box")
	_expect(await _caret_box(renderer, code_edit, 4) == [0, 4], "after the if: the func box")
	_expect(await _caret_box(renderer, code_edit, 5) == [], "outside every box: none")

	code_edit.set_caret_line(2)
	await process_frame
	if renderer._caret_region == null:
		print("FAILURES: %d" % failures)
		quit()
		return
	await _check_fades(renderer, code_edit)
	await _check_folded_pragma(renderer, code_edit, attachment)

	print("FAILURES: %d" % failures)
	quit()


# the box fades in, moving to another box crossfades, and at full weight
# it has the caret fill and the stronger border
func _check_fades(renderer : BoxRenderer, code_edit : CodeEdit) -> void:
	code_edit.set_caret_line(2)
	await create_timer(BoxRenderer.CARET_FADE_IN + 0.1).timeout
	var inner : RegionParser.Region = renderer._caret_region
	_expect(is_equal_approx(renderer._caret_weights.get(inner, 0.0), 1.0), "faded in: %s" % renderer._caret_weights.get(inner, 0.0))

	var base : StyleBoxFlat = renderer._style_for(inner)
	var base_fill : Color = base.bg_color
	var full : StyleBoxFlat = renderer._caret_style(inner, base, 1.0)
	_expect(full.bg_color.is_equal_approx(BoxRenderer.CARET_FILL_FALLBACK), "full: caret fill (no theme: fallback)")
	_expect(is_equal_approx(full.border_color.a, BoxRenderer.CARET_BORDER_ALPHA_FALLBACK / 100.0), "full: border alpha %s" % full.border_color.a)
	_expect(Color(full.border_color, 1.0).is_equal_approx(Color(base.border_color, 1.0)), "full: border keeps its colour")
	_expect(base.bg_color == base_fill and full != base, "the kind's own style untouched")
	var none : StyleBoxFlat = renderer._caret_style(inner, base, 0.0)
	_expect(none.bg_color.is_equal_approx(base.bg_color) and is_equal_approx(none.border_color.a, base.border_color.a), "zero weight: the kind's own look")

	code_edit.set_caret_line(4)
	await create_timer(BoxRenderer.CARET_FADE_IN / 2.0).timeout
	var outer : RegionParser.Region = renderer._caret_region
	var leaving : float = renderer._caret_weights.get(inner, 0.0)
	var entering : float = renderer._caret_weights.get(outer, 0.0)
	_expect(outer != inner and leaving > 0.0 and leaving < 1.0 and entering > 0.0 and entering < 1.0, "crossfade: leaving %.2f, entering %.2f" % [leaving, entering])

	await create_timer(BoxRenderer.CARET_FADE_OUT + 0.1).timeout
	_expect(not inner in renderer._caret_weights and not inner in renderer._caret_styles, "faded out and forgotten")
	_expect(is_equal_approx(renderer._caret_weights.get(outer, 0.0), 1.0), "new box fully in")


func _check_folded_pragma(renderer : BoxRenderer, code_edit : CodeEdit, attachment : BocksAttachment) -> void:
	if not code_edit.has_comment_delimiter("#"):
		code_edit.add_comment_delimiter("#", "", true)
	code_edit.text = PRAGMA_TEXT
	attachment.update_current(code_edit)
	await process_frame
	await process_frame
	_expect(await _caret_box(renderer, code_edit, 2) == [1, 3], "inside the region: the pragma box")
	_expect(_drawn_starts(renderer).has(1), "unfolded pragma drawn: %s" % [_drawn_starts(renderer)])

	code_edit.fold_line(1)
	await process_frame
	await process_frame
	_expect(not _drawn_starts(renderer).has(1), "folded pragma not drawn: %s" % [_drawn_starts(renderer)])
	_expect(await _caret_box(renderer, code_edit, 1) == [0, 6], "caret on the folded pragma: the func box")

	code_edit.fold_line(4)
	await process_frame
	await process_frame
	_expect(_drawn_starts(renderer).has(4), "folded indent block still drawn: %s" % [_drawn_starts(renderer)])

	code_edit.unfold_all_lines()
	await process_frame
	await process_frame
	_expect(_drawn_starts(renderer).has(1), "unfolded again: pragma drawn %s" % [_drawn_starts(renderer)])


# first lines of the boxes drawn on screen
func _drawn_starts(renderer : BoxRenderer) -> Array:
	return renderer._visible_boxes().map(func(box : Array) -> int: return box[0].start_line.line)


# [first line, last line] of the caret box after moving the caret, [] if none.
# CodeEdit sends caret_changed later in the frame, so wait one.
func _caret_box(renderer : BoxRenderer, code_edit : CodeEdit, line : int) -> Array:
	code_edit.set_caret_line(line)
	await process_frame
	var region : RegionParser.Region = renderer._caret_region
	return [] if region == null else [region.start_line.line, region.end_line.line]


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
