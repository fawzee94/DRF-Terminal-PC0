extends SceneTree

# godot --headless --path . --script res://standalone/document_swap_check.gd
# Writes its own user://session.json and builds the whole editor (writes
# layout.cfg): back up the user files first. At startup the whole app
# fades in, no document swaps. A new document fades through like a view
# (ViewSwap): the old one stays on screen fading out, without focus (keys
# dropped), the new one shows at the swap point and takes focus if the
# old one had it; focus elsewhere (the tree) stays. A fast second switch
# lands on the last one; the same document again doesn't swap; closing
# the active one fades in the next.

const SESSION_PATH : String = "user://session.json"
const SWAP_SECONDS : float = ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1

var failures : int = 0


func _initialize() -> void:
	var dir : String = ProjectSettings.globalize_path("res://docs")
	var paths : Array[String] = []
	for file : String in ["features.md", "tasks.md", "open_items.md"]:
		paths.append(dir.path_join(file))
	var session : Dictionary = {"projects": [{"name": "check", "paths": paths, "active": paths[1]}], "current": 0, "views": {}}
	FileAccess.open(SESSION_PATH, FileAccess.WRITE).store_string(JSON.stringify(session))

	await process_frame
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	var manager : DocumentManager = editor.document_manager
	var edits : Dictionary = manager.code_edits
	_expect(not editor._document_swap.is_playing(), "startup: no document swap")
	_expect(editor.modulate.a == 0.0, "startup: app see-through")
	for i : int in 4:
		await process_frame
	var mid : float = editor.modulate.a
	_expect(mid > 0.0 and mid < 1.0, "startup: app fading in, %.2f" % mid)
	await create_timer(StandaloneEditor.APP_FADE_SECONDS + 0.1).timeout
	_expect(editor.modulate.a == 1.0, "startup: app faded in")

	edits[paths[1]].grab_focus()
	manager.switch_to(paths[0])
	_expect(edits[paths[1]].visible and not edits[paths[0]].visible, "fading out: the old one still on screen")
	_expect(root.gui_get_focus_owner() == null, "fading out: no focus, keys dropped")
	await process_frame
	await process_frame
	_expect(edits[paths[1]].modulate.a < 1.0, "old one fading: %.2f" % edits[paths[1]].modulate.a)
	await create_timer(SWAP_SECONDS).timeout
	var shown : CodeEdit = edits[paths[0]]
	_expect(shown.visible and not edits[paths[1]].visible and shown.modulate.a == 1.0 and shown.position.x == 0.0, "settled: new one in place, old one hidden")
	_expect(shown.has_focus(), "focus followed to the new one")

	manager.switch_to(paths[2])
	await process_frame
	manager.switch_to(paths[1])
	await create_timer(SWAP_SECONDS).timeout
	var visible : Array = paths.filter(func(path : String) -> bool: return edits[path].visible)
	_expect(visible == [paths[1]] and edits[paths[1]].modulate.a == 1.0, "fast switches land on the last: %s" % [visible.map(func(path : String) -> String: return path.get_file())])

	editor.sidebar.open_files_tree._tree.grab_focus()
	manager.switch_to(paths[0])
	await create_timer(SWAP_SECONDS).timeout
	_expect(editor.sidebar.open_files_tree._tree.has_focus(), "focus in the tree stays there")

	manager.switch_to(paths[0])
	_expect(not editor._document_swap.is_playing(), "same document again: no swap")

	manager.close_document(paths[0])
	var next : String = manager.active_path
	await create_timer(SWAP_SECONDS).timeout
	_expect(next != "" and edits[next].visible and edits[next].modulate.a == 1.0, "close: the next one shows")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
