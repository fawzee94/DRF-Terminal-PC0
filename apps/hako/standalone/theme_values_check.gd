extends SceneTree

# godot --headless --path . --script res://standalone/theme_values_check.gd
# Changing a theme value tells controls once, not once per stylebox it
# touches, and the value still lands. The line guide alpha survives a
# Text change. Writes user://theme.cfg: back it up.

var failures : int = 0


func _initialize() -> void:
	var label : Label = Label.new()
	root.add_child(label)
	await process_frame
	var values : ThemeValues = ThemeValues.new()
	var border : Color = values.default("border")
	var styles : Array[StyleBoxFlat] = _styles_with_border(values.theme, border)
	var count : Array[int] = [0]
	label.theme_changed.connect(func() -> void: count[0] += 1)

	values.set_value("border", Color.RED)
	await process_frame
	_expect(count[0] == 1, "one theme change for a value: %d" % count[0])
	_expect(not styles.is_empty() and styles.all(func(style : StyleBoxFlat) -> bool: return style.border_color.r == 1.0 and style.border_color.g == 0.0), "border reached its %d styleboxes" % styles.size())

	count[0] = 0
	values.reset_all()
	await process_frame
	_expect(count[0] == 1, "one theme change for reset all: %d" % count[0])
	_expect(styles.all(func(style : StyleBoxFlat) -> bool: return style.border_color.r == border.r), "border back to default")

	values.set_value("guide_alpha", 50)
	_expect(is_equal_approx(_guide(values).a, 0.5), "guide alpha set: %s" % _guide(values).a)
	values.set_value("text", Color.RED)
	_expect(is_equal_approx(_guide(values).a, 0.5) and _guide(values).r == 1.0 and _guide(values).g == 0.0, "guide follows Text, keeps alpha: %s" % _guide(values))
	values.reset_all()
	_expect(is_equal_approx(_guide(values).a, 0.1) and _guide(values).r == values.default("text").r, "guide back to default: %s" % _guide(values))

	# outer corners: square corners stay square (sidebar inner edges)
	var top : StyleBoxFlat = values.theme.get_stylebox("panel", "SidebarPanelTopLeft")
	var square : StyleBoxFlat = values.theme.get_stylebox("panel", "SidebarPanelSquare")
	var bar : StyleBoxFlat = values.theme.get_stylebox("panel", "ToolsPanelBottomRight")
	values.set_value("outer_radius", 10)
	_expect(_radii(top) == [10, 0, 0, 0], "top-left-round panel: %s" % [_radii(top)])
	_expect(_radii(square) == [0, 0, 0, 0], "square panel stays square: %s" % [_radii(square)])
	_expect(_radii(bar) == [0, 0, 10, 0], "bottom-right-round toolbar: %s" % [_radii(bar)])
	values.reset_all()
	_expect(_radii(top) == [16, 0, 0, 0], "top-left-round panel back: %s" % [_radii(top)])

	print("FAILURES: %d" % failures)
	quit()


func _radii(box : StyleBoxFlat) -> Array:
	return range(4).map(func(corner : int) -> int: return box.get_corner_radius(corner))


func _guide(values : ThemeValues) -> Color:
	return values.theme.get_color(ThemeValues.GUIDE_COLOR, "CodeEdit")


func _styles_with_border(theme : Theme, border : Color) -> Array[StyleBoxFlat]:
	var found : Array[StyleBoxFlat] = []
	for type : String in theme.get_stylebox_type_list():
		for style_name : String in theme.get_stylebox_list(type):
			var style : StyleBox = theme.get_stylebox(style_name, type)
			if style is StyleBoxFlat and Color(style.border_color, 1.0) == Color(border, 1.0) and style.border_width_left > 0:
				found.append(style)
	return found


func _expect(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)
