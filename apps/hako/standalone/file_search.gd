class_name FileSearch
extends Node

# signals
signal results_found(paths : PackedStringArray)

# constants
const MAX_RESULTS : int = 200
const DEBOUNCE_SECONDS : float = 0.2
const SKIPPED_DIRS : Array[String] = ["/proc", "/sys", "/dev", "/run", "/nix", "/usr", "/lib", "/lib64", "/bin", "/sbin", "/boot", "/var", "/etc", "/tmp", "/lost+found"]

# regular variables
# where to search; empty = the home folder, then the whole disk
var root : String = ""
# func(name : String) -> bool: which files / folders count; unset = all.
# Runs on the search thread, so hand in a pure function.
var keep : Callable
var _thread : Thread
var _generation : int = 0
var _query : String = ""
var _debounce : Timer = Timer.new()

# overridden built-in virtual methods:

func _ready() -> void:
	_debounce.one_shot = true
	_debounce.wait_time = DEBOUNCE_SECONDS
	_debounce.timeout.connect(_start)
	add_child(_debounce)


func _exit_tree() -> void:
	_cancel()


# regular methods

func search(query : String) -> void:
	_cancel()
	_query = query.to_lower()
	if not _query.is_empty():
		_debounce.start()


# private methods

func _start() -> void:
	_thread = Thread.new()
	_thread.start(_scan.bind(_generation, _query, root, keep))


func _cancel() -> void:
	_generation += 1
	_debounce.stop()
	if _thread:
		_thread.wait_to_finish()
		_thread = null


func _scan(generation : int, query : String, from : String, kept : Callable) -> void:
	var home : String = OS.get_environment("HOME")
	var queue : Array[String] = [home, "/"]
	if not from.is_empty():
		queue = [from]
	var found : int = 0
	var index : int = 0

	while index < queue.size() and found < MAX_RESULTS and generation == _generation:
		var dir : String = queue[index]
		index += 1
		var access : DirAccess = DirAccess.open(dir)
		if access == null:
			continue

		access.include_hidden = true
		var batch : PackedStringArray = []
		for name : String in access.get_files():
			var path : String = dir.path_join(name)
			if found < MAX_RESULTS and name.to_lower().contains(query) and FileAccess.file_exists(path) and (not kept.is_valid() or kept.call(name)):
				batch.append(path)
				found += 1

		for name : String in access.get_directories():
			var sub : String = dir.path_join(name)
			if not (access.is_link(name) or sub == home or sub in SKIPPED_DIRS) and (not kept.is_valid() or kept.call(name)):
				queue.append(sub)

		if not batch.is_empty():
			_emit_results.call_deferred(generation, batch)


func _emit_results(generation : int, batch : PackedStringArray) -> void:
	if generation == _generation:
		results_found.emit(batch)
