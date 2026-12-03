class_name SideFade
extends RefCounted

# One edge of a box fades into the app's background colour: a strip drawn
# over the box's background, see-through at its inner end, the app's
# background at the edge. Squared, in bands: gentle at first, most of it
# toward the edge. Other strips drawn over the box (EdgeFade) ask
# amount_at() so they fade the same way.

# signals
signal changed

# constants
const WIDTH : float = 200.0
const BANDS : int = 8

# regular variables
# which edge fades: the box's left (true) or right
var edge_left : bool = false:
	set(value):
		edge_left = value
		changed.emit()

# static methods

static func background(control : Control) -> Color:
	return (control.get_theme_stylebox("panel", "Panel") as StyleBoxFlat).bg_color


# regular methods

# call it from the box's draw signal: drawn after its background, before
# its children
func draw_on(box : Control) -> void:
	var color : Color = background(box)
	var xs : PackedFloat32Array = band_edges(box.size.x)
	for band : int in BANDS:
		var from : Color = Color(color, amount_at(xs[band], box.size.x))
		var to : Color = Color(color, amount_at(xs[band + 1], box.size.x))
		var points : PackedVector2Array = [Vector2(xs[band], 0), Vector2(xs[band + 1], 0), Vector2(xs[band + 1], box.size.y), Vector2(xs[band], box.size.y)]
		box.draw_polygon(points, [from, to, to, from])


# the x of each band's border in a box this wide, the inner end first
func band_edges(width : float) -> PackedFloat32Array:
	var edge : float = 0.0 if edge_left else width
	var inner : float = edge + WIDTH if edge_left else edge - WIDTH
	var xs : PackedFloat32Array = []
	for border : int in BANDS + 1:
		xs.append(lerpf(inner, edge, float(border) / BANDS))
	return xs


# how far toward the background the box is at x: 0 inside, 1 at the
# edge; a straight line between the bands' borders, as drawn
func amount_at(x : float, width : float) -> float:
	var distance : float = x if edge_left else width - x
	var t : float = clampf(1.0 - distance / WIDTH, 0.0, 1.0)
	var band : int = mini(floori(t * BANDS), BANDS - 1)
	var from : float = float(band) / BANDS
	var to : float = float(band + 1) / BANDS
	return lerpf(from * from, to * to, (t - from) * BANDS)
