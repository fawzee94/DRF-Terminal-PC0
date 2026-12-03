extends SceneTree

# godot --headless --path . --script res://standalone/one_window_check.gd
# One window, with a lock folder of its own (never the app's): the
# running editor claims the lock and opens what a second launch drops in
# its inbox; a second launch hands over and leaves without setting up; a
# lock nobody answers is stale and the launch starts after all. Builds
# whole editors: run it with the user files backed up.

var failures : int = 0


func _initialize() -> void:
	var folder : String = "user://one_window_check"
	var dir : String = ProjectSettings.globalize_path(folder)
	DirAccess.make_dir_recursive_absolute(dir)
	var lock : String = dir.path_join(SingleInstance.LOCK_FILE)
	DirAccess.remove_absolute(lock)
	var file : String = dir.path_join("handed.md")
	FileAccess.open(file, FileAccess.WRITE).store_string("# Handed over\n")

	var running : StandaloneEditor = _editor(folder)
	root.add_child(running)
	await process_frame
	_expect(FileAccess.get_file_as_string(lock) == str(OS.get_process_id()), "the running editor claims the lock")
	SingleInstance.new(folder).send([file] as Array[String])
	await create_timer(StandaloneEditor.INBOX_POLL_SECONDS + 0.3).timeout
	_expect(running.document_manager.active_path == file, "a request's file opens, active")
	_expect(SingleInstance.new(folder).take_inbox().is_empty(), "the request is taken")

	# a second launch while another process holds the lock
	# init: alive, never Godot's child (like a real first launch), never answers
	FileAccess.open(lock, FileAccess.WRITE).store_string("1")
	var left : Array[bool] = [false]
	var second : StandaloneEditor = _editor(folder)
	second.leave = func() -> void: left[0] = true
	root.add_child(second)
	# the running editor's poll takes the request
	await create_timer(StandaloneEditor.INBOX_POLL_SECONDS + 0.5).timeout
	_expect(left[0] and second.document_manager == null, "second launch: handed over, left without setting up")
	second.free()

	# the same, with nobody polling: the lock is stale
	running.free()
	FileAccess.open(lock, FileAccess.WRITE).store_string("1")
	left[0] = false
	var late : StandaloneEditor = _editor(folder)
	late.leave = func() -> void: left[0] = true
	root.add_child(late)
	await create_timer(SingleInstance.HANDOVER_SECONDS + 0.5).timeout
	_expect(not left[0] and late.document_manager != null, "stale lock: the launch starts after all")
	_expect(FileAccess.get_file_as_string(lock) == str(OS.get_process_id()), "and claims the lock")
	_expect(SingleInstance.new(folder).take_inbox().is_empty(), "its untaken request is dropped")
	late.free()
	DirAccess.remove_absolute(lock)
	print("FAILURES: %d" % failures)
	quit()


func _editor(folder : String) -> StandaloneEditor:
	var editor : StandaloneEditor = load("res://standalone/editor.tscn").instantiate()
	editor.one_window = true
	editor.single_instance = SingleInstance.new(folder)
	return editor


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + message)
