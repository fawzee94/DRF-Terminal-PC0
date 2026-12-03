class_name BocksAttachment
extends RefCounted

# regular variables
var editor_parser : Dictionary[CodeEdit, RegionParser] = {}
var editor_renderer : Dictionary[CodeEdit, BoxRenderer] = {}
var editor_clipping_initial_state : Dictionary[CodeEdit, bool] = {}
var document_code_edit : Dictionary = {}

# regular methods

func attach(code_edit : CodeEdit, document_id) -> void:
	if code_edit in editor_parser:
		return

	_enable_editor_clipping(code_edit)

	var parser : RegionParser = RegionParser.new()
	parser.code_edit = code_edit
	code_edit.add_child(parser)
	parser.connect_signals()
	editor_parser[code_edit] = parser

	var renderer : BoxRenderer = BoxRenderer.new()
	renderer.code_edit = code_edit
	renderer.region_parser = parser
	code_edit.add_child(renderer)
	code_edit.move_child(renderer, 0)
	renderer.connect_signals()
	editor_renderer[code_edit] = renderer

	document_code_edit[document_id] = code_edit


func detach(document_id) -> void:
	var code_edit : CodeEdit = document_code_edit.get(document_id)
	if not code_edit:
		return

	_free_code_edit(code_edit)
	document_code_edit.erase(document_id)


func update_current(code_edit : CodeEdit) -> void:
	var parser : RegionParser = editor_parser[code_edit]
	parser.request_parse()


func set_disabled_kinds(code_edit : CodeEdit, names : Array[String]) -> void:
	var parser : RegionParser = editor_parser.get(code_edit)
	if parser:
		parser.set_disabled_kinds(names)


func cleanup_all() -> void:
	for code_edit : CodeEdit in editor_parser.keys():
		_free_code_edit(code_edit)
	document_code_edit.clear()


# private methods

func _free_code_edit(code_edit : CodeEdit) -> void:
	_restore_editor_clipping(code_edit)

	var parser : RegionParser = editor_parser.get(code_edit)
	if parser:
		editor_parser.erase(code_edit)
		parser.disconnect_signals()
		parser.queue_free()

	var renderer : BoxRenderer = editor_renderer.get(code_edit)
	if renderer:
		editor_renderer.erase(code_edit)
		renderer.disconnect_signals()
		renderer.queue_free()


func _enable_editor_clipping(code_edit : CodeEdit) -> void:
	editor_clipping_initial_state[code_edit] = code_edit.clip_contents

	if not editor_clipping_initial_state[code_edit]:
		code_edit.clip_contents = true


func _restore_editor_clipping(code_edit : CodeEdit) -> void:
	if code_edit in editor_clipping_initial_state:
		code_edit.clip_contents = editor_clipping_initial_state[code_edit]
		editor_clipping_initial_state.erase(code_edit)
