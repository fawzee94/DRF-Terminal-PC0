extends SceneTree

# godot --headless --path . --script res://standalone/file_header_swap_check.gd
# Writes its own user://session.json and builds the whole editor (writes
# layout.cfg): back up the user files first. A new document fades the
# file name + info panel through like a view; the new name only shows at
# the swap point; a refresh mid-swap doesn't cut it or leak the new name;
# a fast second switch lands on the last one; off screen (Settings) the
# header just updates.

const SESSION_PATH : String = "user://session.json"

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
	await create_timer(StandaloneEditor.APP_FADE_SECONDS + 0.2).timeout
	var sidebar : Sidebar = editor.sidebar
	# a saved collapsed sidebar hides the header: nothing would fade
	if sidebar.collapsed:
		sidebar.collapse_button.pressed.emit()
		await create_timer(StandaloneEditor.SIDEBAR_SLIDE_SECONDS + 0.1).timeout
	var header : Control = sidebar.file_header
	var name : Label = sidebar.current_file_label.name_label
	_expect(name.text == "tasks" and header.modulate.a == 1.0, "startup: settled on tasks")

	editor.document_manager.switch_to(paths[0])
	# checked before a frame passes: showing a document can take a frame
	# longer than the 0.12 s fade-out (re-wrapping it to a new width)
	_expect(sidebar._file_swap.is_playing() and name.text == "tasks", "fading out, old name still: %s" % name.text)
	sidebar._refresh_now()
	_expect(name.text == "tasks" and sidebar._file_swap.is_playing(), "a refresh mid-swap: swap goes on, no early name")
	await create_timer(ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1).timeout
	_expect(name.text == "features" and header.modulate.a == 1.0 and header.position.x == 0.0, "settled: new name, full, in place")

	editor.document_manager.switch_to(paths[2])
	await process_frame
	editor.document_manager.switch_to(paths[1])
	await create_timer(ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1).timeout
	_expect(name.text == "tasks" and header.modulate.a == 1.0, "fast switches land on the last: %s" % name.text)

	sidebar.settings_button.pressed.emit()
	await create_timer(ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.1).timeout
	editor.document_manager.switch_to(paths[0])
	_expect(name.text == "features" and not sidebar._file_swap.is_playing(), "off screen: updated at once")

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
