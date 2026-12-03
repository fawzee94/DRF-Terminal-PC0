@tool
class_name Bocks
extends EditorPlugin

# signals

# enums

# constants

# static variables

# @export variables

# regular variables
var script_editor : ScriptEditor
var attachment : BocksAttachment = BocksAttachment.new()

# @onready variables

# static methods

# overridden built-in virtual methods:

#func _init():

func _enter_tree() -> void:
	_initial_setup()


func _exit_tree() -> void:
	_cleanup()


func _ready() -> void:
	pass

#func _process():
#func _physics_process():

func _enable_plugin() -> void:
	_update_current_editor()


func _disable_plugin() -> void:
	pass


# signal handling

func connect_signals():
	script_editor.editor_script_changed.connect(_on_editor_changed)
	script_editor.script_close.connect(_on_script_close)


func disconnect_signals():
	if script_editor.editor_script_changed.is_connected(_on_editor_changed):
		script_editor.editor_script_changed.disconnect(_on_editor_changed)

	if script_editor.script_close.is_connected(_on_script_close):
		script_editor.script_close.disconnect(_on_script_close)


# signal firing

func _on_editor_changed(_script):
	_update_current_editor()


func _on_script_close(script : Script):
	attachment.detach(script)


# regular methods

# private methods

func _initial_setup():
	script_editor = EditorInterface.get_script_editor()
	connect_signals()

	var open_editors : Array[ScriptEditorBase] =script_editor.get_open_script_editors()
	for editor : ScriptEditorBase in open_editors:
		_set_up_code_edit(editor)


func _cleanup() -> void:
	disconnect_signals()
	attachment.cleanup_all()


func _update_current_editor():
	var current_editor : ScriptEditorBase = script_editor.get_current_editor()
	if not current_editor:
		return

	var code_edit : CodeEdit = current_editor.get_base_editor()
	_set_up_code_edit(current_editor)
	attachment.update_current(code_edit)


func _set_up_code_edit(editor_base : ScriptEditorBase):
	var editor_script : Script = editor_base.get_script()
	var code_edit : CodeEdit = editor_base.get_base_editor()
	if not code_edit:
		return

	attachment.attach(code_edit, editor_script)


# inner classes
