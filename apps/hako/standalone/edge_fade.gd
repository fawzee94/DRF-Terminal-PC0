class_name EdgeFade
extends Control

# constants
const FADE_HEIGHT : float = 24.0

# regular variables
var target : Control
var _show_top : bool = false
var _show_bottom : bool = false
# handed in (optional): the box's side fade, and the box it fades
var _side_fade : SideFade
var _fade_box : Control

# static methods

static func attach(scroller : Control) -> EdgeFade:
	var fade : EdgeFade = EdgeFade.new()
	fade.target = scroller
	scroller.add_child(fade)
	return fade


# overridden built-in virtual methods:

func _ready() -> void:
	top_level = true
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta : float) -> void:
	var top : bool = false
	var bottom : bool = false
	var bar : VScrollBar = _v_scroll_bar()
	if bar:
		top = bar.value > 0.0
		bottom = bar.value < bar.max_value - bar.page
		_cover_target(bar)
	_follow_target_alpha()
	if top != _show_top or bottom != _show_bottom:
		_show_top = top
		_show_bottom = bottom
		queue_redraw()


func _draw() -> void:
	if _show_top:
		_draw_strip(0.0, FADE_HEIGHT)
	if _show_bottom:
		_draw_strip(size.y, size.y - FADE_HEIGHT)


# regular methods

# the strips fade toward the box's edge the same way the box does
func follow_side_fade(side_fade : SideFade, box : Control) -> void:
	_side_fade = side_fade
	_fade_box = box
	side_fade.changed.connect(queue_redraw)
	queue_redraw()


# private methods

# top_level drops the parents' modulate: take the alpha the target is
# drawn at, so the fade fades out with its panel
func _follow_target_alpha() -> void:
	var alpha : float = 1.0
	var node : Node = target
	while node is CanvasItem:
		alpha *= node.modulate.a
		node = node.get_parent()
	if not is_equal_approx(alpha, modulate.a):
		modulate.a = alpha


# the target's rect, minus a visible scrollbar so the bar isn't faded
func _cover_target(bar : VScrollBar) -> void:
	var rect : Rect2 = target.get_global_rect()
	if bar.is_visible_in_tree() and bar.visibility_layer != 0:
		rect.size.x -= bar.size.x
	if rect != get_global_rect():
		global_position = rect.position
		size = rect.size


func _v_scroll_bar() -> VScrollBar:
	if not is_instance_valid(target):
		return null
	if target.has_method("get_v_scroll_bar"):
		return target.get_v_scroll_bar()
	for child : Node in target.get_children(true):
		if child is VScrollBar:
			return child
	return null


func _background() -> Color:
	var node : Node = target
	while node is Control:
		for style : String in ["normal", "panel"]:
			if not node.has_theme_stylebox(style):
				continue
			var box : StyleBoxFlat = node.get_theme_stylebox(style) as StyleBoxFlat
			if box and box.draw_center and box.bg_color.a > 0.0:
				return box.bg_color
		node = node.get_parent()
	return Color.TRANSPARENT


# solid at the edge, see-through toward the inside; split at the side
# fade's band borders, each its colour there
func _draw_strip(edge_y : float, inner_y : float) -> void:
	var xs : Array[float] = _strip_columns()
	for column : int in xs.size() - 1:
		var left : Color = _solid_at(xs[column])
		var right : Color = _solid_at(xs[column + 1])
		var points : PackedVector2Array = [Vector2(xs[column], edge_y), Vector2(xs[column + 1], edge_y), Vector2(xs[column + 1], inner_y), Vector2(xs[column], inner_y)]
		draw_polygon(points, [left, right, Color(right, 0.0), Color(left, 0.0)])


# where the strip's colour may bend: its ends, and the side fade's band
# borders that fall inside it
func _strip_columns() -> Array[float]:
	var xs : Array[float] = [0.0, size.x]
	if _side_fade:
		for border : float in _side_fade.band_edges(_fade_box.size.x):
			var x : float = border - _box_offset()
			if x > 0.0 and x < size.x:
				xs.append(x)
	xs.sort()
	return xs


# the background under x, the side fade mixed in
func _solid_at(x : float) -> Color:
	var solid : Color = _background()
	if not _side_fade:
		return solid
	return solid.lerp(SideFade.background(self), _side_fade.amount_at(x + _box_offset(), _fade_box.size.x))


# from this strip's x to the faded box's x
func _box_offset() -> float:
	return global_position.x - _fade_box.global_position.x
