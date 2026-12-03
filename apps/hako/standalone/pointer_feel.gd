class_name PointerFeel
extends RefCounted

# How anything clickable answers the pointer, one object per control:
# hovered it lifts (a lighter shade and a little bigger), pressed it
# squishes (a little smaller, springs back). Both are scale, so they
# multiply into one. Sizes go by width: the same few pixels for an icon
# and a wide title, capped for small ones.
# watch() does it for every button under a node: all lift, all but
# checkboxes / toggles squish; a button with the `no_squish` meta doesn't
# squish (its owner squishes something else). attach_text() lifts a
# clickable piece of text (no background), squish() presses anything.
# A container puts its children's scale back to 1 whenever it lays them
# out (every frame while a Reveal slides), so the look is put back on
# after each layout (the parent's sort_children).

# constants
# pressed: this much narrower, at least PRESS_MIN_SCALE
const PRESS_PIXELS : float = 8.0
const PRESS_MIN_SCALE : float = 0.85
const PRESS_SECONDS : float = 0.15
# hovered: this much wider, at most HOVER_MAX_SCALE, and this much lighter
const HOVER_PIXELS : float = 4.0
const HOVER_MAX_SCALE : float = 1.05
const HOVER_BRIGHTNESS : float = 1.15
const HOVER_IN_SECONDS : float = 0.1
const HOVER_OUT_SECONDS : float = 0.15

# regular variables
var _target : Control
# 0 = resting, 1 = fully lifted
var _hover : float = 0.0
# the squish's own scale, 1 at rest
var _press : float = 1.0
var _hover_tween : Tween
var _press_tween : Tween

# static methods

static func press_scale(width : float) -> float:
	return maxf(PRESS_MIN_SCALE, 1.0 - PRESS_PIXELS / maxf(width, 1.0))


static func hover_scale(width : float) -> float:
	return minf(HOVER_MAX_SCALE, 1.0 + HOVER_PIXELS / maxf(width, 1.0))


# Every button under `node`, now and added later.
static func watch(node : Node) -> void:
	for button : Node in node.find_children("*", "BaseButton", true, false):
		_hook(button)
	node.get_tree().node_added.connect(_hook)


static func attach_text(control : Control) -> void:
	control.mouse_entered.connect(func() -> void: _feel_of(control).hover(true))
	control.mouse_exited.connect(func() -> void: _feel_of(control).hover(false))


static func squish(target : Control) -> void:
	_feel_of(target).press()


# regular methods

func hover(on : bool) -> void:
	if _hover_tween:
		_hover_tween.kill()
	var target : float = 1.0 if on else 0.0
	var seconds : float = HOVER_IN_SECONDS if on else HOVER_OUT_SECONDS
	_follow_layout()
	_hover_tween = _target.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	_hover_tween.tween_method(_set_hover, _hover, target, seconds * absf(target - _hover))
	_hover_tween.finished.connect(_rest_if_done)


func press() -> void:
	if _press_tween:
		_press_tween.kill()
	var to_scale : float = press_scale(_target.size.x)
	_follow_layout()
	_press_tween = _target.create_tween()
	_press_tween.tween_method(_set_press, _press, to_scale, PRESS_SECONDS * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_press_tween.tween_method(_set_press, to_scale, 1.0, PRESS_SECONDS * 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_press_tween.finished.connect(_rest_if_done)


# private methods

# node_added fires again when a node is moved (the sidebar on collapse):
# the meta keeps it to one hook per button
static func _hook(node : Node) -> void:
	if not node is BaseButton or node.has_meta(&"pointer_feel_hooked"):
		return
	node.set_meta(&"pointer_feel_hooked", true)
	node.mouse_entered.connect(func() -> void:
		if not node.disabled:
			_feel_of(node).hover(true))
	node.mouse_exited.connect(func() -> void: _feel_of(node).hover(false))
	if node is CheckBox or node is CheckButton:
		return
	node.pressed.connect(func() -> void:
		if not node.has_meta(&"no_squish"):
			_feel_of(node).press())


# callables don't keep a RefCounted alive: the control holds its own
static func _feel_of(target : Control) -> PointerFeel:
	if not target.has_meta(&"pointer_feel"):
		var feel : PointerFeel = PointerFeel.new()
		feel._target = target
		target.set_meta(&"pointer_feel", feel)
	return target.get_meta(&"pointer_feel")


func _set_hover(value : float) -> void:
	_hover = value
	_apply()


func _set_press(value : float) -> void:
	_press = value
	_apply()


# also runs after the parent container laid the target out again
func _apply() -> void:
	if not is_instance_valid(_target):
		return
	var lift : float = lerpf(1.0, hover_scale(_target.size.x), _hover)
	var shade : float = lerpf(1.0, HOVER_BRIGHTNESS, _hover)
	_target.pivot_offset = _target.size / 2.0
	_target.scale = Vector2.ONE * lift * _press
	_target.modulate = Color(shade, shade, shade, _target.modulate.a)


func _follow_layout() -> void:
	var parent : Node = _target.get_parent()
	if parent is Container and not parent.sort_children.is_connected(_apply):
		parent.sort_children.connect(_apply)


# back at rest (not lifted, not squished): let go of the parent's layout
func _rest_if_done() -> void:
	if not is_instance_valid(_target) or _hover > 0.0 or _press != 1.0:
		return
	var parent : Node = _target.get_parent()
	if parent is Container and parent.sort_children.is_connected(_apply):
		parent.sort_children.disconnect(_apply)
	_target.scale = Vector2.ONE
	_target.modulate = Color(1.0, 1.0, 1.0, _target.modulate.a)
