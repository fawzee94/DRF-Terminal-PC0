class_name ViewSwap
extends RefCounted

# Fades from one set of controls to another with a small sideways nudge:
# the old ones fade out drifting back, then the new ones fade in from
# ahead. forward = into a view (content moves right to left), back = the
# reverse. A new play() mid-way finishes the current one at once.
# Containers put a child's position back on every layout, so the nudge is
# put back on after each one (the parent's sort_children).

# constants
const OUT_SECONDS : float = 0.12
const IN_SECONDS : float = 0.18
const NUDGE : float = 12.0

# regular variables
var _tween : Tween
var _old : Array[Control] = []
var _new : Array[Control] = []
var _on_swap : Callable
var _offset : float = 0.0
var _moving : Array[Control] = []

# regular methods

# on_swap runs once the old ones are hidden and the new ones shown (still
# see-through), so it can fill them in and focus them
func play(host : Node, old : Array[Control], new : Array[Control], forward : bool, on_swap : Callable = func() -> void: pass) -> void:
	finish()
	_old = old
	_new = new
	_on_swap = on_swap
	var direction : float = -1.0 if forward else 1.0
	for control : Control in _old:
		control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		control.set_process_input(false)
	_move(_old)
	_tween = host.create_tween()
	_tween.tween_method(_fade_out.bind(direction), 0.0, 1.0, OUT_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_tween.tween_callback(_swap.bind(direction))
	_tween.tween_method(_fade_in.bind(direction), 0.0, 1.0, IN_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_callback(_settle)


func is_playing() -> bool:
	return _tween != null


# jumps to the end of a swap in progress
func finish() -> void:
	if not _tween:
		return
	_tween.kill()
	if _old.any(func(control : Control) -> bool: return control.visible and not control in _new):
		_swap(0.0)
	_settle()


# private methods

func _fade_out(progress : float, direction : float) -> void:
	_set_look(_old, 1.0 - progress, direction * NUDGE * progress)


func _fade_in(progress : float, direction : float) -> void:
	_set_look(_new, progress, -direction * NUDGE * (1.0 - progress))


func _swap(direction : float) -> void:
	for control : Control in _old:
		control.visible = false
		_restore(control)
	_move(_new)
	for control : Control in _new:
		control.visible = true
	_set_look(_new, 0.0, -direction * NUDGE)
	_on_swap.call()


func _settle() -> void:
	_tween = null
	for control : Control in _new:
		_restore(control)
	_set_look(_new, 1.0, 0.0)
	_stop_moving()


func _restore(control : Control) -> void:
	control.modulate.a = 1.0
	control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	control.set_process_input(true)


func _set_look(controls : Array[Control], alpha : float, offset : float) -> void:
	_offset = offset
	for control : Control in controls:
		control.modulate.a = alpha
	_reapply()


# these controls get the nudge, re-applied after their parent lays them out
func _move(controls : Array[Control]) -> void:
	_stop_moving()
	_moving = controls
	for control : Control in _moving:
		var parent : Node = control.get_parent()
		if parent is Container and not parent.sort_children.is_connected(_reapply):
			parent.sort_children.connect(_reapply)


func _stop_moving() -> void:
	_offset = 0.0
	_reapply()
	for control : Control in _moving:
		var parent : Node = control.get_parent()
		if parent is Container and parent.sort_children.is_connected(_reapply):
			parent.sort_children.disconnect(_reapply)
	_moving = []


func _reapply() -> void:
	for control : Control in _moving:
		if is_instance_valid(control):
			control.position.x = _offset
