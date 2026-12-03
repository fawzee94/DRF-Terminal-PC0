extends SceneTree

# godot --headless --path . --script res://standalone/view_swap_check.gd
# ViewSwap fades the old controls out drifting back, then the new ones in
# from ahead, the nudge kept through re-layouts; the old ones take no
# input while fading; a new play() mid-way finishes the current one.

var failures : int = 0


func _initialize() -> void:
	var box : VBoxContainer = VBoxContainer.new()
	box.size = Vector2(200, 200)
	root.add_child(box)
	var a : Control = _panel(box)
	var b : Control = _panel(box)
	b.visible = false
	await process_frame
	var swap : ViewSwap = ViewSwap.new()
	var swapped : Array[int] = [0]

	swap.play(root, [a], [b], true, func() -> void: swapped[0] += 1)
	_expect(a.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED and not a.is_processing_input(), "old takes no input while fading")
	await _relayout_for(box, ViewSwap.OUT_SECONDS / 2.0)
	_expect(a.visible and a.modulate.a > 0.0 and a.modulate.a < 1.0 and a.position.x < 0.0 and not b.visible, "fading out drifts left: alpha %.2f, x %.1f" % [a.modulate.a, a.position.x])
	await _relayout_for(box, ViewSwap.OUT_SECONDS / 2.0 + ViewSwap.IN_SECONDS / 3.0)
	_expect(not a.visible and b.visible and b.modulate.a < 1.0 and b.position.x > 0.0 and swapped[0] == 1, "fading in from the right: alpha %.2f, x %.1f" % [b.modulate.a, b.position.x])
	await create_timer(ViewSwap.IN_SECONDS).timeout
	_expect(not swap.is_playing() and b.modulate.a == 1.0 and b.position.x == 0.0 and a.modulate.a == 1.0 and a.is_processing_input(), "settled: in place, old one restored")

	# back the other way, interrupted half way out by another switch
	swap.play(root, [b], [a], false)
	await _relayout_for(box, ViewSwap.OUT_SECONDS / 2.0)
	_expect(b.position.x > 0.0, "going back drifts right: x %.1f" % b.position.x)
	swap.play(root, [a], [b], true)
	_expect(not b.visible and a.visible and a.position.x == 0.0, "interrupted: the first swap finished at once")
	_expect(a.visible and not a.is_processing_input(), "then the new swap starts from it")
	await create_timer(ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1).timeout
	_expect(b.visible and not a.visible and b.modulate.a == 1.0 and b.position.x == 0.0, "ends on the last target")

	print("FAILURES: %d" % failures)
	quit()


func _panel(box : VBoxContainer) -> Control:
	var panel : ColorRect = ColorRect.new()
	panel.custom_minimum_size = Vector2(100, 50)
	box.add_child(panel)
	return panel


# what the sidebar does around a view: new layouts while it fades
func _relayout_for(box : Container, seconds : float) -> void:
	var timer : SceneTreeTimer = create_timer(seconds)
	while timer.time_left > 0.0:
		box.queue_sort()
		await process_frame


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
