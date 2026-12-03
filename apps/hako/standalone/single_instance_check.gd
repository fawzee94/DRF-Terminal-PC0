extends SceneTree

# godot --headless --path . --script res://standalone/single_instance_check.gd
# The lock and the inbox, in a folder of its own (never the app's own
# user:// lock): who counts as running, release only of our own lock,
# requests taken oldest first and deleted, a stale handover dropped.

var failures : int = 0


func _initialize() -> void:
	var folder : String = "user://single_instance_check"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var lock : String = ProjectSettings.globalize_path(folder.path_join(SingleInstance.LOCK_FILE))
	var instance : SingleInstance = SingleInstance.new(folder)
	DirAccess.remove_absolute(lock)

	_expect(not instance.other_running(), "no lock: nobody running")
	instance.claim()
	_expect(not instance.other_running(), "our own lock: not another one")
	# a live process that isn't ours (init: never Godot's child, like a
	# real first launch)
	FileAccess.open(lock, FileAccess.WRITE).store_string("1")
	_expect(instance.other_running(), "a live process's lock: running")
	instance.release()
	_expect(FileAccess.file_exists(lock), "release leaves another's lock")
	# above the system's highest process id: no such process
	var no_process : String = FileAccess.get_file_as_string("/proc/sys/kernel/pid_max").strip_edges()
	FileAccess.open(lock, FileAccess.WRITE).store_string(no_process)
	_expect(not instance.other_running(), "its process gone: stale, nobody running")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(SingleInstance.INBOX_FOLDER)))
	_expect(instance.take_inbox().is_empty(), "no inbox folder yet: nothing to take")

	var first : String = instance.send(["/a.md"] as Array[String])
	instance.send([] as Array[String])
	_expect(FileAccess.file_exists(first), "a request waits in the inbox")
	var requests : Array[Array] = instance.take_inbox()
	_expect(requests == [["/a.md"], []], "taken oldest first: %s" % [requests])
	_expect(not FileAccess.file_exists(first) and instance.take_inbox().is_empty(), "taken requests are deleted")

	var untaken : String = instance.send(["/b.md"] as Array[String])
	instance.drop_stale(untaken)
	_expect(not FileAccess.file_exists(untaken) and not FileAccess.file_exists(lock), "a stale handover: request and lock dropped")

	instance.claim()
	instance.release()
	_expect(not FileAccess.file_exists(lock), "release removes our own lock")
	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + message)
