extends SceneTree

# guard.sh godot --headless --path . --script res://standalone/side_fade_check.gd
# SideFade's curve (0 inside, squared at the band borders, 1 at the edge,
# either side) and the sidebar's list fades following it: every EdgeFade in
# a sidebar box gets it, and its strip is the app background at the box's
# edge. Builds the whole editor and writes general.cfg / layout.cfg, so run
# it with the user files backed up.

var failures : int = 0


func _initialize() -> void:
	_check_curve()
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1200, 800)
	for frame : int in 10:
		await process_frame
	var sidebar : Sidebar = editor.sidebar
	if sidebar.collapsed:
		sidebar.collapse_button.pressed.emit()
	for frame : int in 40:
		await process_frame
	var fades : Array[Node] = []
	for box : Control in [sidebar.nav_panel, sidebar.outline_panel]:
		fades.append_array(box.find_children("*", "EdgeFade", true, false))
	_check(fades.size() >= 5, "sidebar list fades found: %d" % fades.size())
	_check(fades.all(func(fade : EdgeFade) -> bool: return fade._side_fade == sidebar.side_fade), "each follows the side fade")
	var toggle : CheckBox = sidebar.general_panel._toggles["sidebar_right"]
	for right : bool in [false, true]:
		toggle.button_pressed = right
		for frame : int in 10:
			await process_frame
		_check_edge_colour(fades.filter(func(fade : EdgeFade) -> bool: return fade.is_visible_in_tree() and fade.size.x > 0).front(), right)
	toggle.button_pressed = false
	for frame : int in 10:
		await process_frame
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _check_curve() -> void:
	var fade : SideFade = SideFade.new()
	var width : float = 300.0
	for left : bool in [false, true]:
		fade.edge_left = left
		var edge : float = 0.0 if left else width
		var inside : float = width - edge
		_check(is_equal_approx(fade.amount_at(edge, width), 1.0), "left %s: 1 at the edge" % left)
		_check(fade.amount_at(inside, width) == 0.0, "left %s: 0 deep inside" % left)
		var xs : PackedFloat32Array = fade.band_edges(width)
		var squared : bool = true
		for border : int in xs.size():
			var t : float = float(border) / SideFade.BANDS
			squared = squared and is_equal_approx(fade.amount_at(xs[border], width), t * t)
		_check(squared, "left %s: squared at each band border" % left)


# a strip's colour at the box's faded edge is the app background
func _check_edge_colour(fade : EdgeFade, right : bool) -> void:
	var at_edge : float = fade._fade_box.global_position.x - fade.global_position.x
	if not right:
		at_edge += fade._fade_box.size.x
	var got : Color = fade._solid_at(at_edge)
	var wanted : Color = SideFade.background(fade)
	_check(got.is_equal_approx(wanted), "sidebar right %s: strip at the box edge %s, wanted %s" % [right, got, wanted])


func _check(ok : bool, label : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + label)
