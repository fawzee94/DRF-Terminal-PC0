class_name SingleInstance
extends RefCounted

# One running app per folder. The running one holds a lock file with its
# process id; a second launch drops its paths into the inbox folder for
# it to take, instead of opening a window of its own. A lock whose
# process is gone (or whose handover nobody takes: the id was reused
# after a crash) is stale.

# constants
const LOCK_FILE : String = "running.pid"
const INBOX_FOLDER : String = "inbox"
# a second launch waits this long for its handover to be taken
const HANDOVER_SECONDS : float = 2.0

# regular variables
# where the lock and the inbox live (handed in, e.g. "user://")
var folder : String


func _init(folder_path : String) -> void:
	folder = folder_path


# regular methods

# true when another live process holds the lock
func other_running() -> bool:
	var pid : int = _lock_pid()
	# OS.is_process_running only knows Godot's own child processes
	# ponytail: /proc is Linux only, a Windows / macOS build needs another test
	return pid > 0 and pid != OS.get_process_id() and DirAccess.dir_exists_absolute("/proc/%d" % pid)


func claim() -> void:
	FileAccess.open(_lock_path(), FileAccess.WRITE).store_string(str(OS.get_process_id()))


# only our own lock: a newer instance may have claimed it since
func release() -> void:
	if _lock_pid() == OS.get_process_id():
		DirAccess.remove_absolute(_lock_path())


# One request for the running app: these paths, or none ("come forward").
# Returns the request's file, gone once it's taken.
func send(paths : Array[String]) -> String:
	DirAccess.make_dir_recursive_absolute(_inbox_path())
	# wall-clock microseconds first (comparable between launches): the
	# running app takes requests oldest first
	var stamp : int = int(Time.get_unix_time_from_system() * 1000000.0)
	var file_path : String = _inbox_path().path_join("%017d-%d.json" % [stamp, OS.get_process_id()])
	FileAccess.open(file_path, FileAccess.WRITE).store_string(JSON.stringify(paths))
	return file_path


# the waiting requests' paths, oldest first; each one deleted once read
func take_inbox() -> Array[Array]:
	var requests : Array[Array] = []
	# made by the first request
	if not DirAccess.dir_exists_absolute(_inbox_path()):
		return requests
	var names : PackedStringArray = DirAccess.get_files_at(_inbox_path())
	names.sort()
	for file_name : String in names:
		var file_path : String = _inbox_path().path_join(file_name)
		var paths : Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
		DirAccess.remove_absolute(file_path)
		if paths is Array:
			requests.append(paths)
	return requests


# a handover nobody took: the lock was stale
func drop_stale(request : String) -> void:
	DirAccess.remove_absolute(request)
	DirAccess.remove_absolute(_lock_path())


# private methods

func _lock_pid() -> int:
	if not FileAccess.file_exists(_lock_path()):
		return 0
	return FileAccess.get_file_as_string(_lock_path()).strip_edges().to_int()


func _lock_path() -> String:
	return ProjectSettings.globalize_path(folder.path_join(LOCK_FILE))


func _inbox_path() -> String:
	return ProjectSettings.globalize_path(folder.path_join(INBOX_FOLDER))
