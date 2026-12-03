class_name OpenFilesTree
extends VBoxContainer

# The open files as a tree (an AnimatedTree): their common folder as the
# root, a folder holding only one folder shown on one row ("b/c"),
# folders before files. Collapsed folders are remembered in layout.cfg.
# Row keys: a file's path, a folder's path + "/".

# signals
signal file_selected(path : String)
signal file_close_requested(path : String)
signal files_close_requested(paths : Array[String])
signal untitled_dropped(id : String, dir : String)

# constants
const SETTINGS_PATH : String = "user://layout.cfg"

# regular variables
var _tree : AnimatedTree = AnimatedTree.new()
var _collapsed : Array = []
var _paths : Array[String] = []
# the rows on screen, as layout() gave them
var _shown : Array[Dictionary] = []
# true while rows are added: opening them isn't the user's doing
var _building : bool = false
# right-click: Close only (the folder panel's menu has more)
var _menu : PopupMenu = PopupMenu.new()

# static methods

static func common_dir(paths : Array[String]) -> String:
	var common : String = paths[0].get_base_dir()
	for path : String in paths:
		while not _is_inside(path.get_base_dir(), common):
			common = common.get_base_dir()
	return common


# The rows for these files, in shown order: {key, parent, label,
# is_folder, dir}. The first is the root folder.
static func layout(paths : Array[String]) -> Array[Dictionary]:
	var rows : Array[Dictionary] = []
	if paths.is_empty():
		return rows
	var root_dir : String = common_dir(paths)
	var root_node : Dictionary = {"dirs": {}, "files": []}
	for path : String in paths:
		var node : Dictionary = root_node
		for segment : String in _relative(path.get_base_dir(), root_dir).split("/", false):
			if not segment in node.dirs:
				node.dirs[segment] = {"dirs": {}, "files": []}
			node = node.dirs[segment]
		node.files.append(path)
	_add_rows(rows, "", root_node, root_dir.get_file() if root_dir != "/" else "/", root_dir)
	return rows


# overridden built-in virtual methods:

func _init() -> void:
	_tree.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_tree)
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	_collapsed = config.get_value("open_files", "collapsed", [])
	_tree.row_clicked.connect(func(path : String) -> void: file_selected.emit(path))
	# Enter (or a double-click) switches to the last selected file
	_tree.rows_activated.connect(func(paths : Array[String]) -> void: file_selected.emit(paths.back()))
	_tree.row_middle_clicked.connect(_on_row_middle_clicked)
	_tree.row_right_clicked.connect(func(_key : String, at : Vector2) -> void: _menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO)))
	_menu.add_item("Close", 0)
	_menu.id_pressed.connect(_on_menu_id_pressed)
	add_child(_menu, false, INTERNAL_MODE_FRONT)
	_tree.folder_toggled.connect(_on_folder_toggled)
	_tree.can_drop = func(_path : String, data : Variant) -> bool: return data is Dictionary and data.has("untitled")
	_tree.dropped.connect(_on_dropped)


func _ready() -> void:
	# fades the top / bottom edge like every other scroller
	EdgeFade.attach(_tree)


# signal firing

func _on_row_middle_clicked(key : String) -> void:
	if key.ends_with("/"):
		files_close_requested.emit(_files_under(key))
	else:
		file_close_requested.emit(key)


# the selected files, and every file under a selected folder
func _on_menu_id_pressed(_id : int) -> void:
	var paths : Array[String] = []
	for key : String in _tree.selected():
		for path : String in _files_under(key) if key.ends_with("/") else [key] as Array[String]:
			if not path in paths:
				paths.append(path)
	files_close_requested.emit(paths)


# Only a change the user made is remembered (not rows being added).
func _on_folder_toggled(key : String, is_open : bool) -> void:
	if _building:
		return
	var dir : String = _dir_of_key(key)
	if is_open:
		_collapsed.erase(dir)
	elif not dir in _collapsed:
		_collapsed.append(dir)
	_save()


func _on_dropped(key : String, data : Variant) -> void:
	untitled_dropped.emit(data.untitled, _dir_of_key(key) if key.ends_with("/") else key.get_base_dir())


# regular methods

# Shows these files. Only rows that differ change: a new root (or an
# empty tree) rebuilds at once, otherwise changed rows go and new ones
# come, sliding when `animate`.
func set_paths(paths : Array[String], animate : bool = false) -> void:
	_paths = paths.duplicate()
	var rows : Array[Dictionary] = layout(paths)
	_building = true
	if rows.is_empty() or _shown.is_empty() or rows[0].key != _shown[0].key:
		_tree.clear()
		_shown = []
		# a whole new tree: nothing to slide from
		animate = false
	var wanted : Dictionary = {}
	for row : Dictionary in rows:
		wanted[row.key] = row
	for row : Dictionary in _shown:
		var same : Dictionary = wanted.get(row.key, {})
		if same.get("parent") != row.parent or same.get("label") != row.label:
			_tree.remove_row(row.key, animate)
	# rows come in order, so a row's index is how many siblings came before
	var placed : Dictionary = {}
	for row : Dictionary in rows:
		var index : int = placed.get(row.parent, 0)
		placed[row.parent] = index + 1
		if _tree.has_row(row.key):
			continue
		_tree.add_row(row.key, row.parent, row.label, row.is_folder, index, animate)
		if row.is_folder:
			_tree.set_row_tooltip(row.key, row.dir)
			_tree.set_open(row.key, not row.dir in _collapsed, false)
	_building = false
	_shown = rows


# A document with no row here (Untitled, filtered out) clears the highlight.
func reveal(path : String) -> void:
	if _tree.has_row(path):
		_tree.reveal(path)
	else:
		_tree.deselect_all()


func first_file() -> String:
	for row : Dictionary in _shown:
		if not row.is_folder:
			return row.key
	return ""


# Drops collapsed folders that no open file is inside anymore.
func forget_closed(open_paths : Array[String]) -> void:
	_collapsed = _collapsed.filter(func(dir): return open_paths.any(func(path): return _is_inside(path.get_base_dir(), dir)))
	_save()


func mark_unsaved(paths : Array[String]) -> void:
	for row : Dictionary in _shown:
		if not row.is_folder:
			_tree.set_row_label_style(row.key, &"UnsavedTreeRowLabel" if row.key in paths else &"")


# private methods

# A folder holding just one folder and no files shares its row ("b/c").
static func _add_rows(rows : Array[Dictionary], parent : String, node : Dictionary, label : String, dir : String) -> void:
	while node.files.is_empty() and node.dirs.size() == 1:
		var only : String = node.dirs.keys()[0]
		label = label.path_join(only)
		dir = dir.path_join(only)
		node = node.dirs[only]

	var key : String = dir if dir.ends_with("/") else dir + "/"
	rows.append({"key": key, "parent": parent, "label": label, "is_folder": true, "dir": dir})
	var names : Array = node.dirs.keys()
	names.sort()
	for name : String in names:
		_add_rows(rows, key, node.dirs[name], name, dir.path_join(name))
	node.files.sort()
	for path : String in node.files:
		rows.append({"key": path, "parent": key, "label": path.get_file(), "is_folder": false, "dir": dir})


static func _is_inside(dir : String, ancestor : String) -> bool:
	return dir == ancestor or dir.begins_with(_as_prefix(ancestor))


static func _relative(dir : String, ancestor : String) -> String:
	return "" if dir == ancestor else dir.trim_prefix(_as_prefix(ancestor))


static func _as_prefix(dir : String) -> String:
	return dir if dir.ends_with("/") else dir + "/"


static func _dir_of_key(key : String) -> String:
	return key if key == "/" else key.trim_suffix("/")


func _files_under(key : String) -> Array[String]:
	var paths : Array[String] = []
	paths.assign(_paths.filter(func(path : String) -> bool: return path.begins_with(key)))
	return paths


func _save() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("open_files", "collapsed", _collapsed)
	config.save(SETTINGS_PATH)
