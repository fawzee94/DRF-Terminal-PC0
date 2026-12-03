extends SceneTree

# godot --headless --path . --script res://standalone/pointer_feel_check.gd
# PointerFeel: a hovered button lifts (lighter, a little bigger), a pressed
# one squishes and springs back, both multiplied into one scale, kept
# under re-layouts; sizes go by width. watch() hooks every button, now and
# added later, once even when moved: checkboxes lift but don't squish,
# `no_squish` buttons lift only, disabled ones don't lift. attach_text()
# lifts a piece of text.

const HOVER_WAIT : float = PointerFeel.HOVER_OUT_SECONDS + 0.05
const PRESS_WAIT : float = PointerFeel.PRESS_SECONDS + 0.1

var failures : int = 0


func _initialize() -> void:
	var box : VBoxContainer = VBoxContainer.new()
	root.add_child(box)
	var title : Button = Button.new()
	title.text = "Title"
	box.add_child(title)
	await process_frame

	_expect(PointerFeel.press_scale(15.0) == PointerFeel.PRESS_MIN_SCALE and is_equal_approx(PointerFeel.press_scale(300.0), 1.0 - 8.0 / 300.0), "press size rule: icon %.2f, title %.3f" % [PointerFeel.press_scale(15.0), PointerFeel.press_scale(300.0)])
	_expect(PointerFeel.hover_scale(15.0) == PointerFeel.HOVER_MAX_SCALE and is_equal_approx(PointerFeel.hover_scale(300.0), 1.0 + 4.0 / 300.0), "hover size rule: icon %.2f, title %.3f" % [PointerFeel.hover_scale(15.0), PointerFeel.hover_scale(300.0)])

	# squish under re-layouts (what a sliding Reveal below it causes)
	PointerFeel.squish(title)
	var smallest : float = 1.0
	for i : int in 8:
		box.queue_sort()
		await process_frame
		smallest = minf(smallest, title.scale.x)
	_expect(smallest < 0.99 and smallest >= PointerFeel.press_scale(title.size.x) - 0.001, "shrank to %.3f under re-layouts" % smallest)
	_expect(is_equal_approx(title.pivot_offset.x, title.size.x / 2.0), "squishes around its middle")
	await create_timer(PRESS_WAIT).timeout
	_expect(title.scale == Vector2.ONE and not _follows_layout(box), "springs back to 1 and lets go of the layout")

	PointerFeel.watch(root)
	var later : Button = Button.new()
	later.text = "Later"
	box.add_child(later)
	var check : CheckBox = CheckBox.new()
	box.add_child(check)
	var opted_out : Button = Button.new()
	opted_out.text = "Out"
	opted_out.set_meta(&"no_squish", true)
	box.add_child(opted_out)
	var disabled : Button = Button.new()
	disabled.text = "Off"
	disabled.disabled = true
	box.add_child(disabled)
	await process_frame
	later.reparent(root)
	later.reparent(box)
	await process_frame
	_expect(later.pressed.get_connections().size() == 1 and later.mouse_entered.get_connections().size() == 1, "a moved button is hooked once")

	# hover lifts: bigger and lighter
	later.mouse_entered.emit()
	await create_timer(HOVER_WAIT).timeout
	var lifted : float = PointerFeel.hover_scale(later.size.x)
	_expect(is_equal_approx(later.scale.x, lifted) and is_equal_approx(later.modulate.r, PointerFeel.HOVER_BRIGHTNESS) and later.modulate.a == 1.0, "hovered: %.3f, shade %.2f" % [later.scale.x, later.modulate.r])
	# pressed while hovered: squishes from the lifted size, back to lifted
	later.pressed.emit()
	await process_frame
	await process_frame
	_expect(later.scale.x < lifted, "pressed while hovered squishes: %.3f" % later.scale.x)
	await create_timer(PRESS_WAIT).timeout
	_expect(is_equal_approx(later.scale.x, lifted), "after the press, still lifted: %.3f" % later.scale.x)
	later.mouse_exited.emit()
	await create_timer(HOVER_WAIT).timeout
	_expect(later.scale == Vector2.ONE and later.modulate == Color.WHITE and not _follows_layout(box), "unhovered: back to rest")

	# a checkbox and a no_squish button lift but don't squish
	for button : BaseButton in [check, opted_out]:
		button.mouse_entered.emit()
		await create_timer(HOVER_WAIT).timeout
		var up : float = button.scale.x
		button.pressed.emit()
		await process_frame
		await process_frame
		_expect(up > 1.0 and is_equal_approx(button.scale.x, up), "%s lifts (%.3f), no squish (%.3f)" % [button.get_class(), up, button.scale.x])
		button.mouse_exited.emit()
	disabled.mouse_entered.emit()
	await create_timer(HOVER_WAIT).timeout
	_expect(disabled.scale == Vector2.ONE and disabled.modulate == Color.WHITE, "disabled: no lift")

	# clickable text lifts too
	var text : Label = Label.new()
	text.text = "file name"
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(text)
	await process_frame
	PointerFeel.attach_text(text)
	text.mouse_entered.emit()
	await create_timer(HOVER_WAIT).timeout
	_expect(text.scale.x > 1.0 and text.modulate.r > 1.0, "text lifts: %.3f, shade %.2f" % [text.scale.x, text.modulate.r])
	text.mouse_exited.emit()
	await create_timer(HOVER_WAIT).timeout

	print("FAILURES: %d" % failures)
	quit()


func _follows_layout(box : Container) -> bool:
	return box.sort_children.get_connections().any(func(connection : Dictionary) -> bool: return connection.callable.get_method() == "_apply")


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
