extends SceneTree

# godot --headless --path . --script res://standalone/reveal_check.gd
# Reveal grows / shrinks its child's height while it fades, the child at
# full height meanwhile; reversible mid-way; set_open_now jumps there.

var failures : int = 0


func _initialize() -> void:
	var box : VBoxContainer = VBoxContainer.new()
	root.add_child(box)
	var reveal : Reveal = Reveal.new()
	box.add_child(reveal)
	var content : ColorRect = ColorRect.new()
	content.custom_minimum_size = Vector2(80, 120)
	reveal.add_child(content)
	await process_frame
	_expect(reveal.is_open and reveal.get_combined_minimum_size().y == 120.0, "starts open, full height")

	var settled : Array = []
	reveal.settled.connect(func(is_open : bool) -> void: settled.append(is_open))
	reveal.slide(false)
	await create_timer(Reveal.SECONDS / 2.0).timeout
	var mid : float = reveal.get_combined_minimum_size().y
	_expect(mid > 0.0 and mid < 120.0 and content.modulate.a > 0.0 and content.modulate.a < 1.0, "halfway: %.0f tall, alpha %.2f" % [mid, content.modulate.a])
	_expect(content.size.y == 120.0 and reveal.clip_contents, "child keeps its height, clipped")
	await create_timer(Reveal.SECONDS).timeout
	_expect(not reveal.visible and reveal.get_combined_minimum_size().y == 0.0 and settled == [false], "closed: hidden, no height, settled %s" % [settled])

	reveal.slide(true)
	await create_timer(Reveal.SECONDS / 2.0).timeout
	reveal.slide(false)
	await create_timer(Reveal.SECONDS / 4.0).timeout
	reveal.slide(true)
	await create_timer(Reveal.SECONDS + 0.1).timeout
	_expect(reveal.visible and reveal.get_combined_minimum_size().y == 120.0 and is_equal_approx(content.modulate.a, 1.0), "reversed twice: open, full")

	reveal.set_open_now(false)
	_expect(not reveal.visible and not reveal.is_sliding() and reveal.get_combined_minimum_size().y == 0.0, "set_open_now closes at once")
	reveal.set_open_now(true)
	_expect(reveal.visible and reveal.get_combined_minimum_size().y == 120.0, "set_open_now opens at once")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
