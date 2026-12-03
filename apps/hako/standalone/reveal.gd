class_name Reveal
extends Container

# Shows / hides its one child by growing / shrinking its height while the
# child fades. The child keeps its full height and is clipped meanwhile.

# signals
signal settled(is_open : bool)

# constants
const SECONDS : float = 0.45

# regular variables
var is_open : bool = true
# 0 = closed, 1 = open; the height and the child's alpha follow it
var _progress : float = 1.0
var _tween : Tween

# overridden built-in virtual methods:

func _init() -> void:
	clip_contents = true


func _notification(what : int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _content():
		fit_child_in_rect(_content(), Rect2(0, 0, size.x, _content().get_combined_minimum_size().y))


func _get_minimum_size() -> Vector2:
	if not _content():
		return Vector2.ZERO
	var content : Vector2 = _content().get_combined_minimum_size()
	return Vector2(content.x, content.y * _progress)


# regular methods

# animated, from wherever a slide in progress is
func slide(to_open : bool) -> void:
	if _tween:
		_tween.kill()
	is_open = to_open
	visible = true
	var target : float = 1.0 if to_open else 0.0
	_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(_set_progress, _progress, target, SECONDS * absf(target - _progress))
	_tween.finished.connect(_settle)


func set_open_now(to_open : bool) -> void:
	if _tween:
		_tween.kill()
	is_open = to_open
	_set_progress(1.0 if to_open else 0.0)
	_settle()


func is_sliding() -> bool:
	return _tween != null


# private methods

func _settle() -> void:
	_tween = null
	visible = is_open
	settled.emit(is_open)


func _set_progress(value : float) -> void:
	_progress = value
	if _content():
		_content().modulate.a = value
	update_minimum_size()


func _content() -> Control:
	for child : Node in get_children():
		if child is Control:
			return child
	return null
