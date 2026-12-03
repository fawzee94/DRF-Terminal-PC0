class_name DocumentManager
extends RefCounted

# signals
signal document_opened(path : String)
signal document_closed(path : String)
signal document_saved(path : String)
signal document_switched(path : String)
signal dirty_changed(path : String, dirty : bool)
signal external_change_detected(path : String)
# a file isn't UTF-8 (damaged > 0: that many characters read as �), or is again
signal encoding_changed(path : String, damaged : int)
signal projects_changed
# a save made the folders its file goes in (they didn't exist yet)
signal folders_created(path : String, folders : Array[String])

# constants
const SESSION_PATH : String = "user://session.json"
const WATCH_POLL_SECONDS : float = 1.0

# regular variables
var editor_area : Control
var attachment : BocksAttachment = BocksAttachment.new()
var language_delimiters : LanguageDelimiters = LanguageDelimiters.new()
var region_kind_settings : RegionKindSettings = RegionKindSettings.new()
var syntax_settings : SyntaxSettings = SyntaxSettings.new()
var general_settings : GeneralSettings = GeneralSettings.new()
var code_edits : Dictionary[String, CodeEdit] = {}
var projects : ProjectList = ProjectList.new()
var active_path : String = ""
var _untitled_counter : int = 0
# true while restore_session opens files: one session save at the end, not one per file
var _restoring : bool = false
var _loaded_text : Dictionary[String, String] = {}
var _dirty_paths : Array[String] = []
var _known_mtime : Dictionary[String, int] = {}
var _conflict_path : String = ""
var _pending_views : Dictionary[String, Dictionary] = {}
# per open file: it started with a BOM (written back); characters read as �
var _bom : Dictionary[String, bool] = {}
var _damaged : Dictionary[String, int] = {}

# static methods

# pure: every line without its trailing spaces and tabs
static func strip_trailing_text(text : String) -> String:
	var lines : PackedStringArray = text.split("\n")
	for index : int in lines.size():
		lines[index] = lines[index].rstrip(" \t")
	return "\n".join(lines)


# overridden built-in virtual methods:

func _init(area : Control) -> void:
	editor_area = area
	connect_signals()
	region_kind_settings.load()
	syntax_settings.load()
	language_delimiters.syntax = syntax_settings
	general_settings.load()

	var watch_timer : Timer = Timer.new()
	watch_timer.wait_time = WATCH_POLL_SECONDS
	watch_timer.timeout.connect(_check_active_file_changed)
	editor_area.add_child(watch_timer)
	watch_timer.start()


# signal handling

func connect_signals() -> void:
	document_opened.connect(_on_session_changed)
	document_closed.connect(_on_session_changed)
	document_saved.connect(_on_session_changed)
	document_switched.connect(_on_session_changed)


# signal firing

func _on_session_changed(_path : String) -> void:
	save_session()


# regular methods

func open_file(path : String) -> void:
	if path in code_edits:
		switch_to(path)
		return

	var code_edit : CodeEdit = _build_code_edit()
	language_delimiters.configure(code_edit, path)
	# in the tree (hidden) before the text: lines are shaped once, in the
	# theme's font, not first in Godot's default font and then again
	editor_area.add_child(code_edit)
	var read : Dictionary = TextEncoding.read(path)
	code_edit.text = read.text
	code_edit.clear_undo_history()
	code_edit.indent_use_spaces = _detect_spaces(code_edit.text, code_edit.indent_use_spaces)
	_record_disk_state(path, code_edit.text)
	_bom[path] = read.bom
	_register_document(path, code_edit)
	_set_damaged(path, read.damaged)


# From a template: its text, and its extension in the name
# ("Untitled-3.gd") so the syntax is right before the first save.
func new_document(text : String = "", extension : String = "") -> void:
	_untitled_counter += 1
	var id : String = "Untitled-%d" % _untitled_counter
	if not extension.is_empty():
		id += "." + extension
	var code_edit : CodeEdit = _build_code_edit()
	language_delimiters.configure(code_edit, id)
	editor_area.add_child(code_edit)
	code_edit.text = text
	# undo can't empty the template out
	code_edit.clear_undo_history()
	_register_document(id, code_edit)
	# set from code, the text isn't an edit: report it unsaved here
	_update_dirty(id)


func new_project() -> void:
	switch_project(projects.add())


func new_folder_project(root : String) -> void:
	switch_project(projects.add_folder(root))


# a folder from the command line: its folder project, made if needed
func open_folder(root : String) -> void:
	var index : int = projects.folder_project(root)
	if index == -1:
		new_folder_project(root)
	else:
		switch_project(index)


func set_project_option(index : int, key : String, value : Variant) -> void:
	projects.set_option(index, key, value)
	projects_changed.emit()
	save_session()


func switch_project(index : int) -> void:
	projects.current = index
	var path : String = projects.active()
	if path in code_edits:
		projects_changed.emit()
		switch_to(path)
		return

	# An empty project: hide every document.
	for code_edit : CodeEdit in code_edits.values():
		code_edit.visible = false
	active_path = ""
	projects_changed.emit()
	save_session()


# step 1 = next, -1 = previous; wraps around.
func cycle_project(step : int) -> void:
	switch_project(posmod(projects.current + step, projects.projects.size()))


func rename_project(index : int, new_name : String) -> void:
	projects.rename(index, new_name)
	projects_changed.emit()
	save_session()


# Call once the project's files are closed.
func remove_project(index : int) -> void:
	projects.remove(index)
	switch_project(projects.current)


func needs_save_path() -> bool:
	return active_path.is_empty() or not active_path.is_absolute_path()


func save_as(new_path : String) -> void:
	if active_path.is_empty():
		return

	var old_path : String = active_path
	var code_edit : CodeEdit = code_edits[old_path]
	# written first: if it can't be, the tab stays as it was
	var bom : bool = _bom.get(old_path, false)
	if TextEncoding.write(new_path, code_edit.text, bom) != OK:
		return

	attachment.detach(old_path)
	code_edits.erase(old_path)
	projects.remove_path(old_path)
	_dirty_paths.erase(old_path)
	# the copy keeps the BOM; it's UTF-8 now, so nothing is damaged
	_forget_encoding(old_path)
	projects_changed.emit()
	document_closed.emit(old_path)

	language_delimiters.configure(code_edit, new_path)
	_bom[new_path] = bom
	_record_disk_state(new_path, code_edit.text)

	_register_document(new_path, code_edit)


# After `old` (a file or folder) moved on disk to `new`: every open
# document at or under it follows, keeping its text, undo and unsaved
# state. The shown tab stays shown; nothing switches.
func move_path(old : String, new : String) -> void:
	var moved : Array = code_edits.keys().filter(func(path : String) -> bool: return FileOps.is_inside(path, old))
	for path : String in moved:
		_move_document(path, FileOps.moved_path(path, old, new))
	if not moved.is_empty():
		projects_changed.emit()


func close_document(path : String) -> void:
	if not path in code_edits:
		return

	attachment.detach(path)
	code_edits[path].queue_free()
	code_edits.erase(path)
	projects.remove_path(path)

	var was_active : bool = (active_path == path)
	if was_active:
		active_path = ""

	_loaded_text.erase(path)
	_known_mtime.erase(path)
	_dirty_paths.erase(path)
	_pending_views.erase(path)
	_forget_encoding(path)
	if _conflict_path == path:
		_conflict_path = ""

	projects_changed.emit()
	document_closed.emit(path)

	if was_active and not projects.paths().is_empty():
		switch_to(projects.paths().back())


func save_current() -> void:
	if active_path.is_empty():
		return

	var code_edit : CodeEdit = code_edits[active_path]
	# a path from the command line may sit in folders not made yet
	var folders : Array[String] = FileOps.missing_folders(active_path.get_base_dir())
	if not folders.is_empty() and DirAccess.make_dir_recursive_absolute(active_path.get_base_dir()) == OK:
		folders_created.emit(active_path, folders)
	# unwritable: it stays unsaved, nothing is lost
	if TextEncoding.write(active_path, code_edit.text, _bom.get(active_path, false)) != OK:
		return
	_record_disk_state(active_path, code_edit.text)
	_set_damaged(active_path, 0)
	document_saved.emit(active_path)


func reload_active() -> void:
	if active_path.is_empty() or not active_path in code_edits:
		return

	var code_edit : CodeEdit = code_edits[active_path]
	var read : Dictionary = TextEncoding.read(active_path)
	DocumentView.replace_text(code_edit, read.text)
	_record_disk_state(active_path, code_edit.text)
	_bom[active_path] = read.bom
	_set_damaged(active_path, read.damaged)

	if _conflict_path == active_path:
		_conflict_path = ""


func keep_active() -> void:
	if active_path.is_empty() or not active_path in code_edits:
		return

	_record_disk_state(active_path, FileAccess.get_file_as_string(active_path))

	if _conflict_path == active_path:
		_conflict_path = ""


func overwrite_active() -> void:
	save_current()

	if _conflict_path == active_path:
		_conflict_path = ""


# how many characters read as � (the file isn't UTF-8); 0 when clean
func damaged_count(path : String) -> int:
	return _damaged.get(path, 0)


func is_dirty(path : String) -> bool:
	if not path in code_edits:
		return false

	var text : String = code_edits[path].text
	if not path.is_absolute_path():
		return not text.is_empty()
	return text != _loaded_text.get(path, "")


func dirty_paths() -> Array[String]:
	return code_edits.keys().filter(is_dirty)


func apply_region_kinds(extension : String, disabled : Array[String]) -> void:
	for id : String in code_edits:
		if id.is_absolute_path() and id.get_extension() == extension:
			attachment.set_disabled_kinds(code_edits[id], disabled)


# Re-reads the syntax blocks into every open document; boxes are
# re-parsed since comment delimiters may have changed.
func apply_syntax() -> void:
	for id : String in code_edits:
		language_delimiters.configure(code_edits[id], id)
		attachment.update_current(code_edits[id])


func apply_general_settings() -> void:
	for code_edit : CodeEdit in code_edits.values():
		general_settings.apply(code_edit)
	if active_path in code_edits:
		attachment.update_current(code_edits[active_path])


func uses_spaces() -> bool:
	if active_path.is_empty() or not active_path in code_edits:
		return false
	return code_edits[active_path].indent_use_spaces


func toggle_indent_style() -> void:
	if active_path.is_empty():
		return

	var code_edit : CodeEdit = code_edits[active_path]
	code_edit.indent_use_spaces = not code_edit.indent_use_spaces
	DocumentView.replace_text(code_edit, _convert_indentation(code_edit.text, code_edit.indent_use_spaces, code_edit.indent_size))


func auto_indent() -> void:
	if active_path.is_empty():
		return

	var code_edit : CodeEdit = code_edits[active_path]
	var comment_lines : Dictionary[int, bool] = _comment_lines(code_edit)
	DocumentView.replace_text(code_edit, _auto_indent(code_edit.text, code_edit.indent_use_spaces, code_edit.indent_size, comment_lines))


func fold_all() -> void:
	if active_path.is_empty():
		return
	code_edits[active_path].fold_all_lines()


func unfold_all() -> void:
	if active_path.is_empty():
		return
	var code_edit : CodeEdit = code_edits[active_path]
	code_edit.unfold_all_lines()
	# forget the folds hidden under parents too: opening one would refold them
	var memory : FoldMemory = FoldMemory.of(code_edit)
	if memory:
		memory.restore([])


# spaces and tabs at line ends, one undo step; nothing to strip, no edit
func strip_trailing() -> void:
	if active_path.is_empty():
		return
	var code_edit : CodeEdit = code_edits[active_path]
	var stripped : String = strip_trailing_text(code_edit.text)
	if stripped != code_edit.text:
		DocumentView.replace_text(code_edit, stripped)


func switch_to(path : String) -> void:
	if not path in code_edits:
		return

	var owner : int = projects.owner_of(path)
	if owner != projects.current:
		projects.current = owner
		projects_changed.emit()
	projects.set_active(path)

	for other_path : String in code_edits:
		code_edits[other_path].visible = (other_path == path)

	active_path = path
	_apply_pending_view.call_deferred(path)
	document_switched.emit(path)


func save_session() -> void:
	if _restoring:
		return
	var views : Dictionary = {}
	for path : String in code_edits:
		views[path] = _pending_views.get(path, _session_view(path))
	var session : Dictionary = {"projects": projects.to_data(), "current": projects.current, "views": views}
	var file : FileAccess = FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(session))


func restore_session() -> void:
	if not FileAccess.file_exists(SESSION_PATH):
		return

	var file : FileAccess = FileAccess.open(SESSION_PATH, FileAccess.READ)
	var session : Dictionary = JSON.parse_string(file.get_as_text())
	if not session:
		return

	_pending_views.assign(session.get("views", {}))
	_restoring = true
	# Sessions from before projects become one project.
	var saved : Array = session.get("projects", [{"name": ProjectList.name_for(session.get("paths", [])), "paths": session.get("paths", []), "active": session.get("active", "")}])
	projects = ProjectList.from_data(saved)
	for index : int in saved.size():
		for path : String in saved[index].paths:
			# Set every time: opening a file can switch project.
			projects.current = index
			if FileAccess.file_exists(path):
				open_file(path)
		# Opening switched to each file; put back the saved one.
		projects.projects[index].active = ""
		projects.set_active(saved[index].active)

	switch_project(clampi(int(session.get("current", 0)), 0, projects.projects.size() - 1))
	_restoring = false
	save_session()


# private methods

func _convert_indentation(text : String, use_spaces : bool, indent_size : int) -> String:
	var lines : PackedStringArray = text.split("\n")
	for i : int in lines.size():
		lines[i] = _convert_line_indent(lines[i], use_spaces, indent_size)
	return "\n".join(lines)


func _convert_line_indent(line : String, use_spaces : bool, indent_size : int) -> String:
	var width : int = _indent_width(line, indent_size)
	var content : String = line.strip_edges(true, false)
	var levels : int = width / indent_size
	var remainder : int = width % indent_size
	var unit : String = " ".repeat(indent_size) if use_spaces else "\t"

	return unit.repeat(levels) + " ".repeat(remainder) + content


func _indent_width(line : String, indent_size : int) -> int:
	var width : int = 0
	for ch : String in line:
		if ch == "\t":
			width += indent_size
		elif ch == " ":
			width += 1
		else:
			break
	return width


func _detect_spaces(text : String, fallback : bool) -> bool:
	for line : String in text.split("\n"):
		if line.strip_edges().is_empty():
			continue
		if line.begins_with("\t"):
			return false
		if line.begins_with(" "):
			return true
	return fallback


func _comment_lines(code_edit : CodeEdit) -> Dictionary[int, bool]:
	var found : Dictionary[int, bool] = {}
	var has_markers : bool = not code_edit.get_comment_delimiters().is_empty()
	for i : int in code_edit.get_line_count():
		if has_markers and code_edit.is_in_comment(i) != -1:
			found[i] = true
		elif not has_markers and code_edit.get_line(i).strip_edges().begins_with("#"):
			found[i] = true
	return found


func _auto_indent(text : String, use_spaces : bool, indent_size : int, comment_lines : Dictionary[int, bool]) -> String:
	var unit : String = " ".repeat(indent_size) if use_spaces else "\t"
	var stack : Array[int] = []
	var comments : Array[int] = []
	var lines : PackedStringArray = text.split("\n")

	for i : int in lines.size():
		var content : String = lines[i].strip_edges()
		if content.is_empty():
			continue
		if comment_lines.has(i):
			comments.append(i)
			continue

		var width : int = _indent_width(lines[i], indent_size)
		while not stack.is_empty() and stack.back() > width:
			stack.pop_back()
		if width > (stack.back() if not stack.is_empty() else 0):
			stack.append(width)

		lines[i] = unit.repeat(stack.size()) + content
		_reindent_comments(lines, comments, unit.repeat(stack.size()))

	_reindent_comments(lines, comments, unit.repeat(stack.size()))
	return "\n".join(lines)


func _reindent_comments(lines : PackedStringArray, indices : Array[int], indent : String) -> void:
	for i : int in indices:
		var content : String = lines[i].strip_edges()
		var star_gap : String = " " if content.begins_with("*") else ""
		lines[i] = indent + star_gap + content
	indices.clear()


func _check_active_file_changed() -> void:
	if needs_save_path() or active_path == _conflict_path:
		return

	if not FileAccess.file_exists(active_path):
		return

	var disk_mtime : int = FileAccess.get_modified_time(active_path)
	if disk_mtime == _known_mtime.get(active_path, disk_mtime):
		return

	if not is_dirty(active_path) and general_settings.get_value("auto_reload"):
		reload_active()
	else:
		_conflict_path = active_path
		external_change_detected.emit(active_path)


func _apply_pending_view(path : String) -> void:
	if not path in _pending_views or not path in code_edits or not code_edits[path].visible:
		return
	DocumentView.restore(code_edits[path], _without_stale_folds(path, _pending_views[path]))
	_pending_views.erase(path)


# The view saved in the session, stamped with the file's disk time.
# Unsaved edits may have moved lines, so a dirty file saves no folds.
func _session_view(path : String) -> Dictionary:
	var view : Dictionary = DocumentView.capture(code_edits[path])
	view["mtime"] = _known_mtime.get(path, 0)
	if is_dirty(path):
		view.erase("folds")
	return view


# Folds are line numbers: a file changed outside the app drops them.
func _without_stale_folds(path : String, view : Dictionary) -> Dictionary:
	if int(view.get("mtime", 0)) == _known_mtime.get(path, 0):
		return view
	var fresh : Dictionary = view.duplicate()
	fresh.erase("folds")
	return fresh


func _record_disk_state(path : String, text : String) -> void:
	_loaded_text[path] = text
	_known_mtime[path] = FileAccess.get_modified_time(path)
	_update_dirty(path)


func _update_dirty(path : String) -> void:
	var dirty : bool = is_dirty(path)
	if dirty == (path in _dirty_paths):
		return

	if dirty:
		_dirty_paths.append(path)
	else:
		_dirty_paths.erase(path)
	dirty_changed.emit(path, dirty)


func _on_text_changed(code_edit : CodeEdit) -> void:
	var id : Variant = code_edits.find_key(code_edit)
	if id != null:
		_update_dirty(id)


func _register_document(id : String, code_edit : CodeEdit) -> void:
	code_edits[id] = code_edit
	# a restored session puts each file back in its saved project itself
	if id.is_absolute_path() and not _restoring:
		_join_owning_project(id)
	projects.add_path(id)
	projects_changed.emit()
	attachment.attach(code_edit, id)
	# also asks for the first parse, run once the active document is shown
	attachment.set_disabled_kinds(code_edit, _disabled_kinds_for(id))

	document_opened.emit(id)
	switch_to(id)


# Re-keys one document: every per-path record goes to the new path first,
# then the sidebar hears closed + opened (and unsaved again, if it was).
func _move_document(old : String, new : String) -> void:
	var code_edit : CodeEdit = code_edits[old]
	var was_dirty : bool = old in _dirty_paths
	attachment.detach(old)
	code_edits.erase(old)
	code_edits[new] = code_edit
	_loaded_text[new] = _loaded_text[old]
	_loaded_text.erase(old)
	_known_mtime.erase(old)
	_known_mtime[new] = FileAccess.get_modified_time(new)
	_dirty_paths.erase(old)
	if was_dirty:
		_dirty_paths.append(new)
	if old in _pending_views:
		_pending_views[new] = _pending_views[old]
		_pending_views.erase(old)
	if _conflict_path == old:
		_conflict_path = new
	for record : Dictionary in [_bom, _damaged]:
		if old in record:
			record[new] = record[old]
			record.erase(old)
	projects.rename_path(old, new)
	# the new extension may be another language
	language_delimiters.configure(code_edit, new)
	attachment.attach(code_edit, new)
	attachment.set_disabled_kinds(code_edit, _disabled_kinds_for(new))
	document_closed.emit(old)
	document_opened.emit(new)
	if was_dirty:
		dirty_changed.emit(new, true)
	if active_path == old:
		switch_to(new)


# Reported to the sidebar on every change (and on open, damaged or not).
func _set_damaged(path : String, damaged : int) -> void:
	var was : int = _damaged.get(path, -1)
	_damaged[path] = damaged
	if damaged != was:
		encoding_changed.emit(path, damaged)


func _forget_encoding(path : String) -> void:
	_bom.erase(path)
	_damaged.erase(path)


# Makes the project a new file belongs to current (a folder project's
# outside project is made the first time it's needed).
func _join_owning_project(path : String) -> void:
	var index : int = projects.project_for(path)
	if index == -1:
		index = projects.add_outside(projects.projects[projects.current].root)
	projects.current = index


# untitled documents have no extension to look up, so they get no boxes
func _disabled_kinds_for(id : String) -> Array[String]:
	if not id.is_absolute_path():
		return RegionParser.kind_names()
	return region_kind_settings.get_disabled(id.get_extension())


func _build_code_edit() -> CodeEdit:
	# EditorArea is a container: it sizes the shown CodeEdit, never the hidden ones
	var code_edit : CodeEdit = CodeEdit.new()
	code_edit.visible = false

	code_edit.set_line_folding_enabled(true)
	code_edit.gutters_zero_pad_line_numbers = true
	code_edit.gutters_line_numbers_min_digits = 2
	code_edit.indent_wrapped_lines = true
	code_edit.auto_brace_completion_pairs = {"(": ")", "[": "]", "{": "}"}
	code_edit.indent_use_spaces = general_settings.get_value("indent_use_spaces")
	general_settings.apply(code_edit)
	code_edit.caret_blink = true
	# scrollbars are hidden app-wide; the code keeps its own
	code_edit.get_v_scroll_bar().theme_type_variation = &"CodeVScrollBar"
	code_edit.get_h_scroll_bar().theme_type_variation = &"CodeHScrollBar"
	code_edit.text_changed.connect(_on_text_changed.bind(code_edit))
	code_edit.add_child(FoldMemory.new(code_edit))

	return code_edit
