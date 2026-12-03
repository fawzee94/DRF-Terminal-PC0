extends SceneTree

# godot --headless --path . --script res://standalone/sidebar_corners_check.gd
# Only the sidebar's outer corners are round: on the window's side, the top
# of the first box shown and the bottom of the last; inner corners (and the
# side facing the code) are square. Covers the outline hidden, the toolbar
# on top, collapsed (the toolbar alone, round on the window's side), the
# collapse slide (the toolbar's corners follow it) and the sidebar on the right.
# Sidebar scene only; it writes no user files.

var failures : int = 0


func _initialize() -> void:
	var sidebar : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	root.add_child(sidebar)
	await process_frame
	# the user's saved layout may have the outline hidden
	sidebar.outline_panel.visible = true
	var nav : Control = sidebar.nav_panel
	var outline : Control = sidebar.outline_panel
	var tools : Control = sidebar.tools_panel
	# corners read clockwise from the top left: R round, - square
	_expect("default nav", nav, "R---")
	_expect("default outline", outline, "----")
	_expect("default toolbar", tools, "---R")
	outline.visible = false
	_expect("outline hidden: nav", nav, "R---")
	_expect("outline hidden: toolbar", tools, "---R")
	outline.visible = true
	sidebar.set_toolbar_top(true)
	_expect("toolbar top: toolbar", tools, "R---")
	_expect("toolbar top: nav", nav, "----")
	_expect("toolbar top: outline", outline, "---R")
	outline.visible = false
	_expect("toolbar top, outline hidden: nav", nav, "---R")
	outline.visible = true
	sidebar.set_toolbar_top(false)
	# the collapse slide: the toolbar's top corners round with its progress
	sidebar.set_slide(0.5)
	var top_radius : int = (tools.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_left
	_check(top_radius == 8, "half slid: toolbar top radius %d, wanted 8" % top_radius)
	sidebar.set_slide(0.0)
	_expect("slid back: toolbar", tools, "---R")
	sidebar.set_slide(1.0)
	sidebar.set_collapsed(true)
	_check(not tools.has_theme_stylebox_override("panel"), "collapsed: the slide's style copy is gone")
	_expect("collapsed toolbar", tools, "R--R")
	sidebar.set_collapsed(false)
	_expect("expanded again: toolbar", tools, "---R")
	_expect("expanded again: nav", nav, "R---")
	sidebar.set_side(true)
	_expect("right side: nav", nav, "-R--")
	_expect("right side: toolbar", tools, "--R-")
	sidebar.set_slide(0.5)
	var right_radius : int = (tools.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_right
	_check(right_radius == 8, "right side, half slid: toolbar top-right radius %d, wanted 8" % right_radius)
	sidebar.set_slide(1.0)
	sidebar.set_collapsed(true)
	_expect("right side, collapsed toolbar", tools, "-RR-")
	sidebar.set_collapsed(false)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _check(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)


func _expect(label : String, box : Control, wanted : String) -> void:
	var got : String = _corners(box)
	if got == wanted:
		print("ok   %s %s" % [label, got])
	else:
		failures += 1
		print("FAIL %s: %s, wanted %s" % [label, got, wanted])


func _corners(box : Control) -> String:
	var style : StyleBoxFlat = box.get_theme_stylebox("panel") as StyleBoxFlat
	var marks : String = ""
	for corner : int in 4:
		marks += "R" if style.get_corner_radius(corner) > 0 else "-"
	return marks
