extends SceneTree

# godot --headless --path . --script res://addons/bocks/box_resize_check.gd
# Boxes drawn after the editor is shown or resized match a fresh measure
# of the editor: no lag behind the last size, no boxes clipped to nothing
# on the first show. Changes that don't resize (minimap, gutters, font
# size, folding) update them too; a plain editor redraw (caret blink)
# doesn't redraw them.

const BLOCK : String = "func a():\n\tif x:\n\t\tpass # a longer line for some width\n\t\tpass\n\tvar y = 1\n"

var failures : int = 0


func _initialize() -> void:
	var container : MarginContainer = MarginContainer.new()
	container.size = Vector2(900, 500)
	root.add_child(container)
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.line_folding = true
	code_edit.visible = false
	container.add_child(code_edit)
	code_edit.text = BLOCK.repeat(30)
	var attachment : BocksAttachment = BocksAttachment.new()
	attachment.attach(code_edit, "doc")
	attachment.update_current(code_edit)
	await process_frame
	await process_frame
	var renderer : BoxRenderer = attachment.editor_renderer[code_edit]

	# hidden documents sit at size 0 until shown, like the app's
	code_edit.visible = true
	await _check(renderer, "shown")
	for wrap : int in [TextEdit.LINE_WRAPPING_NONE, TextEdit.LINE_WRAPPING_BOUNDARY]:
		code_edit.wrap_mode = wrap
		container.size = Vector2(500, 500)
		await _check(renderer, "wrap %d, shrunk" % wrap)
		container.size = Vector2(1100, 500)
		await _check(renderer, "wrap %d, grown" % wrap)

	code_edit.minimap_draw = true
	await _check(renderer, "minimap on")
	code_edit.minimap_width = 200
	await _check(renderer, "minimap wider")
	code_edit.gutters_draw_line_numbers = true
	await _check(renderer, "line numbers on")
	code_edit.add_theme_font_size_override("font_size", 30)
	await _check(renderer, "font size")
	code_edit.fold_line(0)
	await _check(renderer, "folded")

	# let the caret box fade (the fold moved the caret) finish first
	await create_timer(BoxRenderer.CARET_FADE_OUT + 0.2).timeout
	var draws : Array[int] = [0]
	renderer.draw.connect(func() -> void: draws[0] += 1)
	code_edit.queue_redraw()
	await process_frame
	await process_frame
	_expect(draws[0] == 0, "a plain editor redraw redrew the boxes %d times" % draws[0])

	print("FAILURES: %d" % failures)
	quit()


# what was drawn against a fresh measure, after the frame
func _check(renderer : BoxRenderer, label : String) -> void:
	await process_frame
	await process_frame
	var drawn : Array = _box_rects(renderer)
	renderer._width_cache.clear()
	renderer._update_editor_visual_data()
	var fresh : Array = _box_rects(renderer)
	var scroll_x : float = renderer.code_edit.get_v_scroll_bar().position.x
	_expect(not fresh.is_empty() and fresh.all(func(rect : Rect2) -> bool: return rect.size.x > 0), "%s: boxes have width %s" % [label, fresh])
	_expect(drawn == fresh, "%s: drawn %s, fresh %s" % [label, drawn, fresh])
	_expect(renderer.text_end_x <= scroll_x, "%s: edge %s past the scrollbar %s" % [label, renderer.text_end_x, scroll_x])


func _box_rects(renderer : BoxRenderer) -> Array:
	return renderer._visible_boxes().map(func(box : Array) -> Rect2: return box[1])


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
