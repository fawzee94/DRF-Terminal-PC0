class_name FileExplorer
extends VBoxContainer

# The Open view's disk tree (an AnimatedTree). A folder is read the first
# time it opens; a big one shows a window of it, PAGE_SIZE entries at a
# time: a "more" row below loads the next page, an "earlier" row above
# the one before (revealing a file deep in a folder opens on its page).
# Row keys: a file's path, a folder's path + "/", its hint rows the
# folder's key + MORE / EARLIER.

# signals
signal files_activated(paths : Array[String])
# choosing a folder (folders_only): a folder was double-clicked / entered
signal folder_activated(path : String)

# constants
const PAGE_SIZE : int = 300
# end a hint row's key (a newline: almost never in a real file name)
const MORE : String = "\n more"
const EARLIER : String = "\n earlier"

# regular variables
var root_dir : String = ""
# lists folders only, for choosing one; takes effect on the next set_root
var folders_only : bool = false
# lists dot-files and dot-folders; takes effect on the next set_root
var show_hidden : bool = false
var _tree : AnimatedTree = AnimatedTree.new()
# folder key → its entries, as entries() read them
var _listing : Dictionary = {}
# folder key → [start, end): the part of its listing shown
var _window : Dictionary = {}

# static methods

# [name, is_folder] pairs: folders first, natural order; dot-names only
# with hidden; broken symlinks out; an unreadable folder has none.
static func entries(dir : String, only_folders : bool, hidden : bool) -> Array[Array]:
	var access : DirAccess = DirAccess.open(dir)
	if access == null:
		return []
	access.include_hidden = true
	var folders : Array[Array] = []
	var files : Array[Array] = []
	for name : String in access.get_directories():
		if hidden or not name.begins_with("."):
			folders.append([name, true])
	if not only_folders:
		for name : String in access.get_files():
			if (hidden or not name.begins_with(".")) and FileAccess.file_exists(dir.path_join(name)):
				files.append([name, false])
	var by_name : Callable = func(a : Array, b : Array) -> bool: return a[0].naturalnocasecmp_to(b[0]) < 0
	folders.sort_custom(by_name)
	files.sort_custom(by_name)
	return folders + files


# overridden built-in virtual methods:

func _init() -> void:
	_tree.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_tree)
	_tree.folder_opening.connect(_on_folder_opening)
	_tree.row_clicked.connect(_on_row_clicked)
	_tree.rows_activated.connect(_on_rows_activated)
	_tree.folder_activated.connect(_on_folder_activated)


func _ready() -> void:
	# fades the top / bottom edge like every other scroller
	EdgeFade.attach(_tree)


# signal firing

func _on_folder_opening(key : String) -> void:
	if not _listing.has(key):
		_listing[key] = entries(_dir_of(key), folders_only, show_hidden)
		_window[key] = [0, 0]
		_show_next(key, false)


func _on_row_clicked(key : String) -> void:
	_load_hint(key)


# a hint row among them loads its page; the files open
func _on_rows_activated(keys : Array[String]) -> void:
	var files : Array[String] = []
	for key : String in keys:
		if not _load_hint(key):
			files.append(key)
	if not files.is_empty():
		files_activated.emit(files)


func _on_folder_activated(key : String) -> void:
	if folders_only:
		folder_activated.emit(_dir_of(key))


# regular methods

# The root's row, opened with a slide: the listing slides in.
func set_root(dir : String) -> void:
	root_dir = dir
	_tree.clear()
	_listing.clear()
	_window.clear()
	if dir.is_empty():
		return
	var key : String = _key_of(dir, true)
	_tree.add_row(key, "", dir.get_file() if dir != "/" else "/", true, -1, false)
	_tree.set_open(key, true)


func focus() -> void:
	_tree.grab_focus()


# Reads every folder on the way; a folder whose window doesn't hold the
# next step jumps to the page that does, so nothing before it loads.
func reveal(path : String) -> void:
	var key : String = _key_of(root_dir, true)
	if root_dir.is_empty() or not path.begins_with(key):
		_tree.deselect_all()
		return
	var parts : PackedStringArray = path.trim_prefix(key).split("/", false)
	for i : int in parts.size():
		_on_folder_opening(key)
		var index : int = _listing[key].find([parts[i], i < parts.size() - 1])
		if index == -1:
			return
		if index < _window[key][0] or index >= _window[key][1]:
			_show_page_of(key, index)
		key = _key_of(key + parts[i], i < parts.size() - 1)
	_tree.reveal(path)


# private methods

# A hint row's page; false for any other row.
func _load_hint(key : String) -> bool:
	if key.ends_with(MORE):
		_show_next(key.trim_suffix(MORE), true)
	elif key.ends_with(EARLIER):
		_show_earlier(key.trim_suffix(EARLIER), true)
	else:
		return false
	return true


# The next page goes in below the window, before the more row.
func _show_next(key : String, animate : bool) -> void:
	var start : int = _window[key][0]
	var end : int = mini(_window[key][1] + PAGE_SIZE, _listing[key].size())
	_tree.remove_row(key + MORE, false)
	for entry : Array in _listing[key].slice(_window[key][1], end):
		_add_entry(key, entry, -1, animate)
	_window[key] = [start, end]
	_show_hints(key, animate)


# The page above the window goes in at the top, under the earlier row.
func _show_earlier(key : String, animate : bool) -> void:
	var start : int = maxi(_window[key][0] - PAGE_SIZE, 0)
	var page : Array = _listing[key].slice(start, _window[key][0])
	_tree.remove_row(key + EARLIER, false)
	for i : int in page.size():
		_add_entry(key, page[i], i, animate)
	_window[key] = [start, _window[key][1]]
	_show_hints(key, animate)


# Swaps the window for the page holding `index`, at once.
func _show_page_of(key : String, index : int) -> void:
	for child : String in _tree.children_of(key):
		_tree.remove_row(child, false)
	var start : int = index - index % PAGE_SIZE
	_window[key] = [start, start]
	_show_next(key, false)


# The earlier row on top and the more row below, each while there's
# something that way, counting it.
func _show_hints(key : String, animate : bool) -> void:
	var before : int = _window[key][0]
	var after : int = _listing[key].size() - _window[key][1]
	if before > 0 and not _tree.has_row(key + EARLIER):
		_tree.add_row(key + EARLIER, key, "", false, 0, animate)
		_tree.set_row_hint(key + EARLIER)
	if after > 0 and not _tree.has_row(key + MORE):
		_tree.add_row(key + MORE, key, "", false, -1, animate)
		_tree.set_row_hint(key + MORE)
	_tree.set_row_label(key + EARLIER, "%s earlier — click to load" % FileInfoPanel.grouped(before))
	_tree.set_row_label(key + MORE, "%s more — click to load, or use the search" % FileInfoPanel.grouped(after))


func _add_entry(key : String, entry : Array, index : int, animate : bool) -> void:
	_tree.add_row(_key_of(_dir_of(key).path_join(entry[0]), entry[1]), key, entry[0], entry[1], index, animate)


static func _key_of(path : String, is_folder : bool) -> String:
	return path.trim_suffix("/") + "/" if is_folder else path


static func _dir_of(key : String) -> String:
	return key if key == "/" else key.trim_suffix("/")
