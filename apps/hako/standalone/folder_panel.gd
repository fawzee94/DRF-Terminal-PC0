class_name FolderPanel
extends VBoxContainer

# A folder project's whole folder in an AnimatedTree. Folders are listed
# the first time they open; the project's ticks decide what's hidden;
# open files get an icon and always keep a row. Row keys are absolute
# paths, folders with a trailing "/".

# signals
signal file_clicked(path : String)
signal files_activated(paths : Array[String])
signal file_close_requested(path : String)
# middle-click on a folder: the open files under it
signal files_close_requested(paths : Array[String])
signal open_folders_changed(folders : Array[String])
signal untitled_dropped(id : String, dir : String)
# a right-click menu action on tree keys (folders end in "/"): "copy" /
# "move" into `target`, "duplicate", "rename", "set_extension", "delete"
signal file_action_requested(action : String, keys : Array[String], target : String)

# enums
# the right-click menu, in order; the ids are the values
enum MenuItem { CUT, COPY, PASTE, DUPLICATE, RENAME, SET_EXTENSION, CLOSE, DELETE }

# constants
const MENU_LABELS : Dictionary = {
	MenuItem.CUT: "Cut",
	MenuItem.COPY: "Copy",
	MenuItem.PASTE: "Paste",
	MenuItem.DUPLICATE: "Duplicate",
	MenuItem.RENAME: "Rename…",
	MenuItem.SET_EXTENSION: "Set extension…",
	MenuItem.CLOSE: "Close",
	MenuItem.DELETE: "Delete…",
}
# the input action (rebindable in Keybinds) behind an item's key
const MENU_KEYS : Dictionary = {
	MenuItem.CUT: "file_cut",
	MenuItem.COPY: "file_copy",
	MenuItem.PASTE: "file_paste",
	MenuItem.DUPLICATE: "file_duplicate",
	MenuItem.RENAME: "file_rename",
	MenuItem.DELETE: "file_delete",
}
# what the editor is asked to do for the items it handles
const MENU_ACTIONS : Dictionary = {
	MenuItem.DUPLICATE: "duplicate",
	MenuItem.RENAME: "rename",
	MenuItem.SET_EXTENSION: "set_extension",
	MenuItem.DELETE: "delete",
}
const OPEN_GLYPH : String = "\uf444"
# how often the shown folders are compared with the disk
const CHECK_SECONDS : float = 1.0

# regular variables
var _tree : AnimatedTree = AnimatedTree.new()
# the filter's matches, shown instead of the tree while there's a query
var _results : ItemList = ItemList.new()
var _search : FileSearch = FileSearch.new()
var _query : String = ""
var _project : Dictionary = {}
var _open_paths : Array[String] = []
var _unsaved : Array[String] = []
# true while rows are rebuilt: opening saved folders isn't a change to report
var _building : bool = false
var _menu : PopupMenu = PopupMenu.new()
# the row the menu was opened on: Paste lands in it (or its folder)
var _menu_row : String = ""
# keys copied or cut, waiting for a Paste; cut rows are dimmed
var _clipboard : Array[String] = []
var _clipboard_cut : bool = false

# static methods

# What the project's ticks let through, by file or folder name.
static func is_shown(name : String, project : Dictionary) -> bool:
	if name.begins_with(".") and not project.get("show_hidden", false):
		return false
	var extension : String = "." + name.get_extension().to_lower()
	return not (project.get("hide_extensions", false) and extension in project.get("hidden_extensions", []))


# [name, is_folder] pairs: folders first, each part in natural order.
static func listing(dir : String, project : Dictionary) -> Array[Array]:
	var access : DirAccess = DirAccess.open(dir)
	if access == null:
		return []
	access.include_hidden = true
	var folders : Array[Array] = []
	var files : Array[Array] = []
	for name : String in access.get_directories():
		if is_shown(name, project):
			folders.append([name, true])
	for name : String in access.get_files():
		if is_shown(name, project):
			files.append([name, false])
	folders.sort_custom(_before)
	files.sort_custom(_before)
	return folders + files


# Which menu items work for these selected keys: {MenuItem: enabled}.
# The project's root can only take a Paste or a Close.
static func menu_state(keys : Array[String], root_key : String, has_clipboard : bool, open_paths : Array[String]) -> Dictionary:
	var has_root : bool = root_key in keys
	var has_file : bool = keys.any(func(key : String) -> bool: return not key.ends_with("/"))
	var has_open : bool = not _open_under(keys, open_paths).is_empty()
	return {
		MenuItem.CUT: not has_root,
		MenuItem.COPY: not has_root,
		MenuItem.PASTE: has_clipboard,
		MenuItem.DUPLICATE: not has_root,
		MenuItem.RENAME: keys.size() == 1 and not has_root,
		MenuItem.SET_EXTENSION: has_file,
		MenuItem.CLOSE: has_open,
		MenuItem.DELETE: not has_root,
	}


# overridden built-in virtual methods:

func _init() -> void:
	_tree.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_tree)
	_results.size_flags_vertical = SIZE_EXPAND_FILL
	_results.visible = false
	_results.item_clicked.connect(_on_result_clicked)
	add_child(_results)
	_search.results_found.connect(_on_results_found)
	add_child(_search)
	_tree.folder_opening.connect(_on_folder_opening)
	_tree.folder_toggled.connect(_on_folder_toggled)
	_tree.row_clicked.connect(func(path : String) -> void: file_clicked.emit(path))
	_tree.rows_activated.connect(func(paths : Array[String]) -> void: files_activated.emit(paths))
	_tree.row_middle_clicked.connect(_on_row_middle_clicked)
	_tree.row_right_clicked.connect(_on_row_right_clicked)
	_tree.can_drop = func(_path : String, data : Variant) -> bool: return data is Dictionary and data.has("untitled")
	_tree.dropped.connect(_on_dropped)
	for item : int in MENU_LABELS:
		if item in [MenuItem.RENAME, MenuItem.CLOSE]:
			_menu.add_separator()
		if item in MENU_KEYS:
			# the shortcut puts the item's current keys on its right
			_menu.add_shortcut(KeybindSettings.shortcut_for(MENU_KEYS[item]), item)
			_menu.set_item_text(_menu.get_item_index(item), MENU_LABELS[item])
		else:
			_menu.add_item(MENU_LABELS[item], item)
	_menu.id_pressed.connect(_on_menu_id_pressed)
	_tree.gui_input.connect(_on_tree_gui_input)
	add_child(_menu, false, INTERNAL_MODE_FRONT)
	var timer : Timer = Timer.new()
	timer.wait_time = CHECK_SECONDS
	timer.autostart = true
	timer.timeout.connect(func() -> void: if is_visible_in_tree(): check_now())
	add_child(timer)


func _ready() -> void:
	# fades the top / bottom edge like every other scroller
	EdgeFade.attach(_tree)
	EdgeFade.attach(_results)


# signal firing

# a folder listed before may be out of date by now
func _on_folder_opening(key : String) -> void:
	if _tree.children_of(key).is_empty():
		_fill(key)
	else:
		_sync(key)


func _on_folder_toggled(_key : String, _is_open : bool) -> void:
	if not _building:
		open_folders_changed.emit(_tree.open_folders())


func _on_row_middle_clicked(key : String) -> void:
	if key.ends_with("/"):
		var under : Array[String] = []
		under.assign(_open_paths.filter(func(path : String) -> bool: return path.begins_with(key)))
		if not under.is_empty():
			files_close_requested.emit(under)
	elif key in _open_paths:
		file_close_requested.emit(key)


func _on_row_right_clicked(key : String, at : Vector2) -> void:
	_menu_row = key
	var state : Dictionary = menu_state(_tree.selected(), _key_of(_project.get("root", ""), true), not _clipboard.is_empty(), _open_paths)
	for item : int in state:
		_menu.set_item_disabled(_menu.get_item_index(item), not state[item])
	_menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


# The menu's keys, while the tree has focus (code keeps its own Ctrl+C).
func _on_tree_gui_input(event : InputEvent) -> void:
	for item : int in MENU_KEYS:
		# exact: Ctrl+Shift+C isn't Ctrl+C
		if event.is_action_pressed(MENU_KEYS[item], false, true):
			_tree.accept_event()
			_run_key(item)
			return


func _on_menu_id_pressed(id : int) -> void:
	var keys : Array[String] = _tree.selected()
	match id:
		MenuItem.CUT, MenuItem.COPY:
			_set_clipboard(keys, id == MenuItem.CUT)
		MenuItem.PASTE:
			var target : String = _dir_of(_menu_row) if _menu_row.ends_with("/") else _menu_row.get_base_dir()
			file_action_requested.emit("move" if _clipboard_cut else "copy", _clipboard.duplicate(), target)
			# a cut moves once; a copy can be pasted again
			if _clipboard_cut:
				_set_clipboard([], false)
		MenuItem.CLOSE:
			files_close_requested.emit(_open_under(keys, _open_paths))
		_:
			file_action_requested.emit(MENU_ACTIONS[id], keys, "")


func _on_results_found(paths : PackedStringArray) -> void:
	var root : String = _project.get("root", "")
	for path : String in paths:
		var folder : String = path.get_base_dir().trim_prefix(root).trim_prefix("/")
		var index : int = _results.add_item(TreeRow.FILE_GLYPH + " " + path.get_file() + "  " + folder)
		_results.set_item_metadata(index, path)
		_results.set_item_tooltip(index, path)


func _on_result_clicked(index : int, _at : Vector2, button : int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		file_clicked.emit(_results.get_item_metadata(index))


func _on_dropped(key : String, data : Variant) -> void:
	untitled_dropped.emit(data.untitled, _dir_of(key) if key.ends_with("/") else key.get_base_dir())


# regular methods

# A new root or new ticks rebuild the rows (open folders kept); otherwise
# only the open files' icons and kept rows change.
func show_project(project : Dictionary, open_paths : Array[String]) -> void:
	var rebuild : bool = false
	for key : String in ["root", "show_hidden", "hide_extensions", "hidden_extensions"]:
		rebuild = rebuild or project.get(key) != _project.get(key)
	var open_folders : Array = project.get("open_folders", []) if project.get("root") != _project.get("root") else _tree.open_folders()
	_project = project.duplicate(true)
	var closed : Array[String] = []
	closed.assign(_open_paths.filter(func(path : String) -> bool: return not path in open_paths))
	_open_paths = open_paths.duplicate()
	if rebuild:
		_rebuild(open_folders)
		# the new folder or ticks change what the query finds
		var query : String = _query
		_query = ""
		filter(query)
	for path : String in closed:
		_tree.set_row_icon(path, "")
		_tree.set_row_label_style(path, &"")
		if _tree.has_row(path) and not is_shown(path.get_file(), _project):
			_tree.remove_row(path)
	for path : String in _open_paths:
		_keep_row(path)
		_tree.set_row_icon(path, OPEN_GLYPH)
		_style(path)


# A query swaps the tree for a flat list of matching files anywhere in
# the folder, by the project's ticks; an empty one brings the tree back.
func filter(query : String) -> void:
	if query == _query:
		return
	_query = query
	_results.clear()
	_results.visible = not query.is_empty()
	_tree.visible = query.is_empty()
	_search.root = _project.get("root", "")
	_search.keep = is_shown.bind(_project.duplicate(true))
	_search.search(query)


func first_result() -> String:
	return _results.get_item_metadata(0) if _results.item_count > 0 else ""


# Lists any folder on the way that was never opened, then reveals.
func reveal(path : String) -> void:
	var root : String = _project.get("root", "")
	if root.is_empty() or not path.begins_with(_key_of(root, true)):
		_tree.deselect_all()
		return
	var key : String = _key_of(root, true)
	for part : String in path.trim_prefix(key).get_base_dir().split("/", false):
		if _tree.children_of(key).is_empty():
			_fill(key)
		key += part + "/"
		# a folder the ticks hide, holding no open file: nothing to show
		if not _tree.has_row(key):
			return
	if _tree.children_of(key).is_empty():
		_fill(key)
	_tree.reveal(path)


func mark_unsaved(paths : Array[String]) -> void:
	_unsaved = paths.duplicate()
	for path : String in _open_paths:
		_style(path)


# Brings the root and every open folder in line with the disk; rows that
# didn't change stay as they are.
func check_now() -> void:
	var root : String = _project.get("root", "")
	if root.is_empty():
		return
	if not DirAccess.dir_exists_absolute(root):
		if not _tree.children_of("").is_empty():
			_tree.clear()
		return
	if not _tree.has_row(_key_of(root, true)):
		_rebuild([])
	_sync(_key_of(root, true))
	for key : String in _tree.open_folders():
		_sync(key)


# private methods

func _rebuild(open_folders : Array) -> void:
	_building = true
	_tree.clear()
	var root : String = _project.get("root", "")
	if not root.is_empty():
		var root_key : String = _key_of(root, true)
		_tree.add_row(root_key, "", _project.get("name", root.get_file()), true, -1, false)
		_tree.set_open(root_key, true, false)
		var keys : Array = open_folders.duplicate()
		# parents before their children, so each one's row exists by then
		keys.sort_custom(func(a : String, b : String) -> bool: return a.length() < b.length())
		for key : String in keys:
			_tree.set_open(key, true, false)
	_building = false


# Adds the folder's rows: what the ticks show, plus open files they hide.
func _fill(key : String) -> void:
	for entry : Array in listing(_dir_of(key), _project):
		_tree.add_row(_key_of(_dir_of(key).path_join(entry[0]), entry[1]), key, entry[0], entry[1], -1, false)
	for path : String in _open_paths:
		_keep_row(path)


# Rows gone from disk slide out (an open file's row stays, dimmed); new
# ones slide in at their sorted place.
# ponytail: children_of per added row is O(n²) in a folder's size; fine
# at a few hundred entries, keep an index map if big folders stutter.
func _sync(key : String) -> void:
	if not _tree.has_row(key):
		return
	var wanted : Array[String] = []
	var is_folder : Dictionary = {}
	for entry : Array in listing(_dir_of(key), _project):
		var child : String = _key_of(_dir_of(key).path_join(entry[0]), entry[1])
		wanted.append(child)
		is_folder[child] = entry[1]
	for child : String in _tree.children_of(key):
		if child in _open_paths:
			_style(child)
		elif not child in wanted and not _holds_open_file(child):
			_tree.remove_row(child)
	for i : int in wanted.size():
		if _tree.has_row(wanted[i]):
			continue
		# placed before the next listed row that's already there
		var index : int = -1
		for later : String in wanted.slice(i + 1):
			if _tree.has_row(later):
				index = _tree.children_of(key).find(later)
				break
		_tree.add_row(wanted[i], key, wanted[i].trim_suffix("/").get_file(), is_folder[wanted[i]], index)


# An open file the ticks hide still gets its row, and so does any hidden
# folder on the way to it, once the folder above them is listed.
func _keep_row(path : String) -> void:
	var parent : String = _key_of(_project.get("root", ""), true)
	if not path.begins_with(parent) or not _tree.has_row(parent):
		return
	var parts : PackedStringArray = path.trim_prefix(parent).split("/", false)
	# a folder row made here holds only what's kept, so it counts as listed
	var made : bool = false
	for i : int in parts.size():
		var is_folder : bool = i < parts.size() - 1
		var key : String = _key_of(parent + parts[i], is_folder)
		if not _tree.has_row(key):
			if _tree.children_of(parent).is_empty() and not made:
				return
			_tree.add_row(key, parent, parts[i], is_folder, _sorted_index(parent, parts[i], is_folder), false)
			made = true
		parent = key


# Where a row goes among the folder's rows: folders first, natural order.
func _sorted_index(parent : String, name : String, is_folder : bool) -> int:
	var siblings : Array[String] = _tree.children_of(parent)
	for i : int in siblings.size():
		var sibling_is_folder : bool = siblings[i].ends_with("/")
		var sibling_name : String = siblings[i].trim_suffix("/").get_file()
		if (is_folder and not sibling_is_folder) or (is_folder == sibling_is_folder and name.naturalnocasecmp_to(sibling_name) < 0):
			return i
	return -1


# a hidden folder stays while an open file is inside it
func _holds_open_file(key : String) -> bool:
	return key.ends_with("/") and _open_paths.any(func(path : String) -> bool: return path.begins_with(key))


# gone from disk beats unsaved: there's nothing on disk to differ from
func _style(path : String) -> void:
	var style : StringName = &""
	if _is_cut(path) or not FileAccess.file_exists(path):
		style = &"DimLabel"
	elif path in _unsaved:
		style = &"UnsavedTreeRowLabel"
	_tree.set_row_label_style(path, style)


# Like the menu on the selection, greyed the same way. Paste lands in
# the last selected row (or the root when nothing is selected).
func _run_key(item : int) -> void:
	var keys : Array[String] = _tree.selected()
	var root_key : String = _key_of(_project.get("root", ""), true)
	if keys.is_empty() and item != MenuItem.PASTE:
		return
	if not menu_state(keys, root_key, not _clipboard.is_empty(), _open_paths)[item]:
		return
	_menu_row = keys.back() if not keys.is_empty() else root_key
	_on_menu_id_pressed(item)


func _set_clipboard(keys : Array[String], is_cut : bool) -> void:
	# the old cut rows lose their dim, the new ones get it
	var restyle : Array[String] = []
	if _clipboard_cut:
		restyle.assign(_clipboard)
	_clipboard.assign(keys)
	_clipboard_cut = is_cut
	if is_cut:
		restyle.append_array(keys)
	for key : String in restyle:
		_restyle(key)


# an open file keeps its own look rules; any other row is dimmed or plain
func _restyle(key : String) -> void:
	if key in _open_paths:
		_style(key)
	else:
		_tree.set_row_label_style(key, &"DimLabel" if _is_cut(key) else &"")


func _is_cut(key : String) -> bool:
	return _clipboard_cut and key in _clipboard


# the open files at or under these keys
static func _open_under(keys : Array[String], open_paths : Array[String]) -> Array[String]:
	var under : Array[String] = []
	under.assign(open_paths.filter(func(path : String) -> bool: return keys.any(func(key : String) -> bool: return FileOps.is_inside(path, _dir_of(key)))))
	return under


static func _key_of(path : String, is_folder : bool) -> String:
	return path.trim_suffix("/") + "/" if is_folder else path


static func _dir_of(key : String) -> String:
	return key if key == "/" else key.trim_suffix("/")


static func _before(a : Array, b : Array) -> bool:
	return a[0].naturalnocasecmp_to(b[0]) < 0
