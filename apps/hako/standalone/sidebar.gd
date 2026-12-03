class_name Sidebar
extends VBoxContainer

# signals
signal new_requested
signal new_from_template_requested(template_name : String)
signal template_delete_requested(template_name : String)
signal templates_folder_requested
signal new_project_requested
signal project_cycle_requested(step : int)
signal project_selected(index : int)
signal project_close_requested(index : int)
signal project_rename_requested(index : int, new_name : String)
signal save_requested
signal save_as_requested
signal save_as_template_requested
signal print_requested
signal close_requested
signal indent_toggle_requested
signal auto_indent_requested
signal fold_all_requested
signal go_to_line_requested
signal unfold_all_requested
signal strip_trailing_requested
signal document_selected(path : String)
signal document_close_requested(path : String)
signal documents_close_requested(paths : Array[String])
signal file_open_requested(path : String)
signal region_kinds_changed(extension : String, disabled : Array[String])
signal general_settings_changed
signal syntax_changed
signal collapse_requested(collapsed : bool)
signal untitled_dropped(id : String, dir : String)
signal folder_project_requested(root : String)
signal project_option_changed(index : int, key : String, value : Variant)
signal hidden_extensions_requested(index : int)
signal file_action_requested(action : String, keys : Array[String], target : String)

# constants
const SPACES_GLYPH : String = ""
const TABS_GLYPH : String = ""
# bars: no arrow, so it reads the same with the sidebar on either side
const COLLAPSE_GLYPH : String = "\uf0c9"
const OUTLINE_GLYPH : String = "\uf03a"
# the new project button's right-click menu
const NEW_PROJECT_ID : int = 0
const NEW_FOLDER_PROJECT_ID : int = 1
# the save button's right-click menu
const SAVE_ID : int = 0
const SAVE_AS_ID : int = 1
const SAVE_AS_TEMPLATE_ID : int = 2
# the new button's right-click menu; templates count up from the first id
const NEW_DOCUMENT_ID : int = 0
const OPEN_TEMPLATES_ID : int = 1
const DELETE_TEMPLATE_ID : int = 2
const NO_TEMPLATES_ID : int = 3
const FIRST_TEMPLATE_ID : int = 100
# the outline toggle: how long the empty panel takes to shrink / grow
const OUTLINE_SHRINK_SECONDS : float = 0.25

# regular variables
# the split holding the main panel and the outline panel
@onready var panels : Control = $OutlineSplit
@onready var nav_panel : Control = %NavPanel
@onready var tools_panel : Control = $ToolsPanel
@onready var collapse_button : Button = %CollapseButton
@onready var view_header : Control = %ViewHeader
@onready var back_button : Button = %BackButton
@onready var view_title : Label = %ViewTitle
@onready var new_project_button : Button = %NewProjectButton
@onready var project_bar : ProjectBar = %ProjectBar
@onready var new_button : Button = %NewButton
@onready var open_button : Button = %OpenButton
@onready var save_button : Button = %SaveButton
@onready var print_button : Button = %PrintButton
@onready var close_button : Button = %CloseButton
# shows / hides the outline panel (outline_wanted)
@onready var outline_button : Button = %OutlineButton
@onready var indent_style_button : Button = %IndentStyleButton
@onready var auto_indent_setting_button : Button = %AutoIndentSettingButton
@onready var go_to_line_button : Button = %GoToLineButton
@onready var fold_all_button : Button = %FoldAllButton
@onready var unfold_all_button : Button = %UnfoldAllButton
@onready var strip_trailing_button : Button = %StripTrailingButton
@onready var find_replace_button : Button = %FindReplaceButton
@onready var settings_button : Button = %SettingsButton
@onready var pin_bar : PinBar = %ToolsBar
@onready var settings_view : SettingsView = %SettingsView
@onready var find_replace_view : FindReplaceView = %FindReplaceView
@onready var region_kinds_panel : RegionKindsPanel = %RegionKindsView
@onready var general_panel : GeneralPanel = %GeneralPanel
@onready var syntax_panel : SyntaxPanel = %SyntaxPanel
@onready var theme_panel : ThemePanel = %ThemePanel
@onready var documents_view : Control = %DocumentsView
@onready var file_picker : FilePicker = %PickerView
@onready var open_files_tree : OpenFilesTree = %OpenFilesTree
@onready var folder_panel : FolderPanel = %FolderPanel
@onready var current_file_label : CurrentFileLabel = %CurrentFileLabel
@onready var file_info_panel : FileInfoPanel = %FileInfoPanel
@onready var file_info_reveal : Reveal = %FileInfoReveal
@onready var file_header : Control = %FileHeader
@onready var unsaved_section : Control = %UnsavedSection
@onready var unsaved_list : ItemList = %UnsavedList
@onready var document_filter : LineEdit = %DocumentFilter
@onready var outline_pane : OutlinePane = %OutlinePane
# under the main panel, shown only with the Documents view
@onready var outline_panel : Control = %OutlinePanel
var paths : Array[String] = []
var unsaved_ids : Array[String] = []
var dirty_paths : Array[String] = []
# path → characters read as � (the file isn't UTF-8), handed in by the editor
var damaged : Dictionary[String, int] = {}
var active_path : String = ""
var collapsed : bool = false
# which side of the window the sidebar sits on (the fade is on the other)
var on_right : bool = false
# the boxes' edge facing the code fades into the app background
var side_fade : SideFade = SideFade.new()
# the toolbar toggle: the outline panel shows on Documents only when true;
# saved in layout.cfg
var outline_wanted : bool = true
var _outline_tween : Tween
# while the toggle animates: the saved divider (put back at the end), the
# divider with the empty panel at its smallest, the normal gap
var _outline_offset : int = 0
var _outline_closed : int = 0
var _outline_separation : int = 0
# the view on screen (or on its way): read this, not the views' `visible`,
# which lags while a swap fades
var _shown_view : Control
var _view_swap : ViewSwap = ViewSwap.new()
# the file name + info panel fade through like a view when the document changes
var _file_swap : ViewSwap = ViewSwap.new()
# shown in the info panel from the swap point on
var _active_editor : CodeEdit
var _shown_unsaved : Array[String] = []
# a refresh is already on its way this frame
var _refresh_queued : bool = false
var _project_paths : Array = []
var _current_project : int = 0
# what the last refresh showed: files only slide when neither changed
var _last_filter : String = ""
var _last_project : int = -1
# the Open view is choosing a new folder project's folder
var _picking_folder : bool = false
var _new_project_menu : PopupMenu = PopupMenu.new()
var _save_menu : PopupMenu = PopupMenu.new()
var _new_menu : PopupMenu = PopupMenu.new()
var _delete_template_menu : PopupMenu = PopupMenu.new()
# what the new menu lists, in its order (read each time it opens)
var _template_names : Array[String] = []
# handed in by the editor: where templates are kept
var templates_dir : String = Templates.FOLDER

# overridden built-in virtual methods:

func _ready() -> void:
	# a box showing or hiding moves the sidebar's outer edges
	for box : Control in [panels, nav_panel, outline_panel, tools_panel]:
		box.visibility_changed.connect(_round_outer_corners)
	_round_outer_corners()
	for box : Control in [nav_panel, outline_panel, tools_panel]:
		box.draw.connect(side_fade.draw_on.bind(box))
		side_fade.changed.connect(box.queue_redraw)
	collapse_button.pressed.connect(func(): collapse_requested.emit(not collapsed))
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	outline_wanted = config.get_value("outline", "visible", true)
	outline_button.text = OUTLINE_GLYPH
	outline_button.set_pressed_no_signal(outline_wanted)
	outline_button.toggled.connect(set_outline_wanted)
	set_collapsed(false)
	new_project_button.pressed.connect(func(): new_project_requested.emit())
	new_project_button.gui_input.connect(_on_new_project_button_gui_input)
	_new_project_menu.add_item("New project", NEW_PROJECT_ID)
	_new_project_menu.add_item("New project+", NEW_FOLDER_PROJECT_ID)
	_new_project_menu.id_pressed.connect(_on_new_project_menu_id_pressed)
	add_child(_new_project_menu, false, INTERNAL_MODE_FRONT)
	project_bar.project_option_changed.connect(func(index, key, value): project_option_changed.emit(index, key, value))
	project_bar.hidden_extensions_requested.connect(func(index): hidden_extensions_requested.emit(index))
	folder_panel.file_clicked.connect(func(path): file_open_requested.emit(path))
	folder_panel.files_activated.connect(_on_files_activated)
	folder_panel.file_close_requested.connect(func(path): document_close_requested.emit(path))
	folder_panel.files_close_requested.connect(func(file_paths): documents_close_requested.emit(file_paths))
	folder_panel.untitled_dropped.connect(func(id, dir): untitled_dropped.emit(id, dir))
	folder_panel.file_action_requested.connect(func(action, keys, target): file_action_requested.emit(action, keys, target))
	folder_panel.open_folders_changed.connect(func(folders): project_option_changed.emit(_current_project, "open_folders", folders))
	file_picker.folder_picked.connect(_on_folder_picked)
	project_bar.project_selected.connect(func(index): project_selected.emit(index))
	project_bar.project_close_requested.connect(func(index): project_close_requested.emit(index))
	project_bar.project_rename_requested.connect(func(index, new_name): project_rename_requested.emit(index, new_name))
	new_button.pressed.connect(func(): new_requested.emit())
	new_button.gui_input.connect(_on_new_button_gui_input)
	_new_menu.id_pressed.connect(_on_new_menu_id_pressed)
	_delete_template_menu.id_pressed.connect(_on_delete_template_id_pressed)
	# a submenu lives inside the menu it opens from
	_new_menu.add_child(_delete_template_menu)
	add_child(_new_menu, false, INTERNAL_MODE_FRONT)
	open_button.pressed.connect(_toggle_view.bind(file_picker))
	save_button.pressed.connect(func(): save_requested.emit())
	save_button.gui_input.connect(_on_save_button_gui_input)
	# an action shortcut shows the action's current keys, rebinding included
	_save_menu.add_shortcut(KeybindSettings.shortcut_for("save"), SAVE_ID)
	_save_menu.set_item_text(SAVE_ID, "Save")
	_save_menu.add_shortcut(KeybindSettings.shortcut_for("save_as"), SAVE_AS_ID)
	_save_menu.set_item_text(SAVE_AS_ID, "Save as…")
	_save_menu.add_item("Save as template…", SAVE_AS_TEMPLATE_ID)
	_save_menu.id_pressed.connect(_on_save_menu_id_pressed)
	add_child(_save_menu, false, INTERNAL_MODE_FRONT)
	print_button.pressed.connect(func(): print_requested.emit())
	close_button.pressed.connect(func(): close_requested.emit())
	indent_style_button.pressed.connect(func(): indent_toggle_requested.emit())
	auto_indent_setting_button.pressed.connect(func(): auto_indent_requested.emit())
	go_to_line_button.pressed.connect(func(): go_to_line_requested.emit())
	fold_all_button.pressed.connect(func(): fold_all_requested.emit())
	unfold_all_button.pressed.connect(func(): unfold_all_requested.emit())
	strip_trailing_button.pressed.connect(func(): strip_trailing_requested.emit())
	find_replace_button.pressed.connect(_toggle_view.bind(find_replace_view))
	open_files_tree.file_selected.connect(func(path): document_selected.emit(path))
	open_files_tree.file_close_requested.connect(func(path): document_close_requested.emit(path))
	open_files_tree.files_close_requested.connect(func(file_paths): documents_close_requested.emit(file_paths))
	unsaved_list.item_selected.connect(_on_unsaved_selected)
	unsaved_list.item_clicked.connect(_on_unsaved_clicked)
	unsaved_list.set_drag_forwarding(_unsaved_drag_data, Callable(), Callable())
	open_files_tree.untitled_dropped.connect(func(id, dir): untitled_dropped.emit(id, dir))
	document_filter.text_changed.connect(func(_query): _refresh())
	document_filter.text_submitted.connect(_on_document_filter_submitted)
	document_filter.gui_input.connect(_on_document_filter_gui_input)
	file_picker.file_picked.connect(_on_file_picked)
	file_picker.files_picked.connect(_on_files_picked)
	file_picker.cancelled.connect(_toggle_view.bind(file_picker))
	settings_button.pressed.connect(_toggle_view.bind(settings_view))
	back_button.pressed.connect(_close_view)
	current_file_label.clicked.connect(file_info_panel.toggle)
	# clickable text: lifts when hovered (no background), squishes when clicked
	PointerFeel.attach_text(current_file_label)
	current_file_label.clicked.connect(func() -> void: PointerFeel.squish(current_file_label))
	file_info_panel.open_changed.connect(file_info_reveal.slide)
	file_info_reveal.set_open_now(file_info_panel.open)
	settings_view.cancelled.connect(_toggle_view.bind(settings_view))
	settings_view.title_changed.connect(func() -> void: view_title.text = _view_titles()[settings_view])
	find_replace_view.cancelled.connect(_toggle_view.bind(find_replace_view))
	region_kinds_panel.kinds_changed.connect(func(extension, disabled): region_kinds_changed.emit(extension, disabled))
	general_panel.changed.connect(func(): general_settings_changed.emit())
	syntax_panel.changed.connect(func(): syntax_changed.emit())
	for pinnable : Pinnable in _pinnables():
		pinnable.page_requested.connect(_on_page_requested)
	pin_bar.register(_pinnables())
	_refresh()
	_match_header_heights()
	for scroller : Control in [unsaved_list, file_picker.search_results, settings_view.get_node("SettingsScroll")]:
		EdgeFade.attach(scroller)
	# the lists' top / bottom fades follow the side fade
	for box : Control in [nav_panel, outline_panel, tools_panel]:
		for fade : Node in box.find_children("*", "EdgeFade", true, false):
			(fade as EdgeFade).follow_side_fade(side_fade, box)


func _notification(what : int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_match_header_heights()


func _input(event : InputEvent) -> void:
	for action : String in _shortcuts():
		# Exact: Ctrl+Shift+Tab must not also count as Ctrl+Tab.
		if event.is_action_pressed(action, false, true):
			get_viewport().set_input_as_handled()
			_shortcuts()[action].call()
			return


# regular methods

# collapsed: only the toolbar is left; the parent decides where it goes
func set_collapsed(value : bool) -> void:
	collapsed = value
	_stop_outline_fade()
	# a slide's corners end here: the theme's own style again
	tools_panel.remove_theme_stylebox_override("panel")
	# the whole split, or the sidebar keeps its gap above the toolbar
	panels.visible = not value
	nav_panel.visible = not value
	outline_panel.visible = not value and _outline_shown()
	collapse_button.text = COLLAPSE_GLYPH
	collapse_button.tooltip_text = "Expand sidebar" if value else "Collapse sidebar"


# the toolbar toggle: fades the outline panel out (the main panel takes
# the height) or back in; saved
func set_outline_wanted(value : bool) -> void:
	outline_wanted = value
	outline_button.set_pressed_no_signal(value)
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	config.set_value("outline", "visible", value)
	config.save(SplitMemory.SETTINGS_PATH)
	if collapsed or not _documents_shown():
		return
	_fade_outline(value)


# while the sidebar slides: both panels shown (the outline only with
# Documents), fading with set_slide
func show_panels_for_slide() -> void:
	_stop_outline_fade()
	panels.visible = true
	nav_panel.visible = true
	outline_panel.visible = _outline_shown()


# one step of the collapse slide (0 expanded → 1 collapsed): the panels
# fade, and the toolbar's corners facing them round as it's left alone
func set_slide(progress : float) -> void:
	set_panels_alpha(1.0 - progress)
	var facing_top : bool = tools_panel.get_index() != 0
	_morph_corners(tools_panel, facing_top, progress)


func set_panels_alpha(alpha : float) -> void:
	nav_panel.modulate.a = alpha
	outline_panel.modulate.a = alpha


# the toolbar above the file name, or under everything (the default)
func set_toolbar_top(top : bool) -> void:
	move_child(tools_panel, 0 if top else -1)
	_round_outer_corners()


func set_side(right : bool) -> void:
	on_right = right
	_round_outer_corners()
	side_fade.edge_left = right


func add_document(path : String) -> void:
	if path.is_absolute_path():
		paths.append(path)
	else:
		unsaved_ids.append(path)
	_refresh()


func remove_document(path : String) -> void:
	paths.erase(path)
	unsaved_ids.erase(path)
	dirty_paths.erase(path)
	damaged.erase(path)
	_refresh()


# The tree and Unsaved list show only the current project's files; a
# folder project shows its whole folder instead of the tree.
func show_projects(projects : Array, current : int) -> void:
	project_bar.show_projects(projects, current)
	_project_paths = projects[current].paths
	_current_project = current
	var is_folder : bool = ProjectList.is_folder(projects[current])
	folder_panel.visible = is_folder
	open_files_tree.visible = not is_folder
	if is_folder:
		var files : Array[String] = []
		files.assign(projects[current].paths.filter(func(path : String) -> bool: return path.is_absolute_path()))
		folder_panel.show_project(projects[current], files)
	_refresh()


# after the editor changed files on disk: the folder panel catches up now
func refresh_folder() -> void:
	folder_panel.check_now()


func forget_closed_folders() -> void:
	open_files_tree.forget_closed(paths)


# A new document swaps the file header (unless it's off screen or a view
# swap is fading it); the same one again (a refresh) leaves a swap alone.
func reveal(path : String) -> void:
	var changed : bool = path != active_path
	active_path = path
	if changed and file_header.is_visible_in_tree() and not _view_swap.is_playing():
		_file_swap.play(self, [file_header], [file_header], true, _show_file_header)
	elif changed:
		_file_swap.finish()
		_show_file_header()
	elif not _file_swap.is_playing():
		_show_file_header()
	open_files_tree.reveal(path)
	if folder_panel.visible:
		folder_panel.reveal(path)
	unsaved_list.deselect_all()
	if path in _shown_unsaved:
		unsaved_list.select(_shown_unsaved.find(path))
	_show_dirty()


# 0: the file reads as clean UTF-8 again
func set_damaged(path : String, count : int) -> void:
	if count > 0:
		damaged[path] = count
	else:
		damaged.erase(path)
	if path == active_path and not _file_swap.is_playing():
		_show_file_header()


func set_dirty(path : String, dirty : bool) -> void:
	if dirty:
		dirty_paths.append(path)
	else:
		dirty_paths.erase(path)
		if path == active_path and not _file_swap.is_playing():
			file_info_panel.show_file(path)
	_refresh()


func set_region_kind_settings(settings : RegionKindSettings) -> void:
	region_kinds_panel.settings = settings


func set_general_settings(settings : GeneralSettings) -> void:
	general_panel.settings = settings


func set_syntax_settings(settings : SyntaxSettings) -> void:
	syntax_panel.settings = settings


# the info panel follows it from reveal() on (after the swap's fade-out)
func set_active_editor(code_edit : CodeEdit) -> void:
	find_replace_view.target = code_edit
	_active_editor = code_edit


# null code_edit: no document, the outline empties
func set_outline_document(code_edit : CodeEdit, parser : RegionParser, extension : String) -> void:
	outline_pane.set_document(code_edit, parser, extension)


func set_indent_icon(uses_spaces : bool) -> void:
	indent_style_button.get_node("Pinnable").glyph = SPACES_GLYPH if uses_spaces else TABS_GLYPH


func zoom_code(step : int) -> void:
	theme_panel.zoom_code(step)


# signal firing

func _on_unsaved_selected(index : int) -> void:
	document_selected.emit(_shown_unsaved[index])


func _on_unsaved_clicked(index : int, _at_position : Vector2, mouse_button_index : int) -> void:
	if mouse_button_index == MOUSE_BUTTON_MIDDLE:
		document_close_requested.emit(_shown_unsaved[index])


# Dragging an Unsaved entry carries its id; the tree takes the drop.
func _unsaved_drag_data(at_position : Vector2) -> Variant:
	var index : int = unsaved_list.get_item_at_position(at_position, true)
	if index < 0:
		return null
	var preview : Label = Label.new()
	preview.text = unsaved_list.get_item_text(index)
	unsaved_list.set_drag_preview(preview)
	return {"untitled": _shown_unsaved[index]}


func _on_document_filter_submitted(_text : String) -> void:
	if folder_panel.visible and not folder_panel.first_result().is_empty():
		file_open_requested.emit(folder_panel.first_result())
		return
	var first : String = open_files_tree.first_file()
	if first.is_empty() and not _shown_unsaved.is_empty():
		first = _shown_unsaved[0]
	if not first.is_empty():
		document_selected.emit(first)


func _on_document_filter_gui_input(event : InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		document_filter.accept_event()
		document_filter.clear()
		_refresh()


func _on_file_picked(path : String) -> void:
	_toggle_view(file_picker)
	file_open_requested.emit(path)


func _on_files_activated(file_paths : Array[String]) -> void:
	for path : String in file_paths:
		file_open_requested.emit(path)


func _on_new_project_button_gui_input(event : InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_new_project_menu.popup(Rect2i(Vector2i(event.global_position), Vector2i.ZERO))


func _on_new_project_menu_id_pressed(id : int) -> void:
	if id == NEW_PROJECT_ID:
		new_project_requested.emit()
	elif _shown_view != file_picker:
		_picking_folder = true
		_toggle_view(file_picker)


func _on_new_button_gui_input(event : InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_fill_new_menu()
		_new_menu.popup(Rect2i(Vector2i(event.global_position), Vector2i.ZERO))


func _on_new_menu_id_pressed(id : int) -> void:
	if id == NEW_DOCUMENT_ID:
		new_requested.emit()
	elif id == OPEN_TEMPLATES_ID:
		templates_folder_requested.emit()
	elif id >= FIRST_TEMPLATE_ID:
		new_from_template_requested.emit(_template_names[id - FIRST_TEMPLATE_ID])


func _on_delete_template_id_pressed(index : int) -> void:
	template_delete_requested.emit(_template_names[index])


func _on_save_button_gui_input(event : InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_save_menu.popup(Rect2i(Vector2i(event.global_position), Vector2i.ZERO))


func _on_save_menu_id_pressed(id : int) -> void:
	if id == SAVE_ID:
		save_requested.emit()
	elif id == SAVE_AS_ID:
		save_as_requested.emit()
	else:
		save_as_template_requested.emit()


func _on_folder_picked(path : String) -> void:
	_toggle_view(file_picker)
	folder_project_requested.emit(path)


func _on_files_picked(file_paths : Array[String]) -> void:
	_toggle_view(file_picker)
	for path : String in file_paths:
		file_open_requested.emit(path)


# a pinned page: opens Settings on it, or closes Settings while it's shown
func _on_page_requested(page : Control) -> void:
	# collapsed, a pin only opens (its page may already be the one shown)
	var was_collapsed : bool = collapsed
	_expand()
	if _shown_view == settings_view and settings_view.page() == page and not was_collapsed:
		_toggle_view(settings_view)
		return
	if _shown_view != settings_view:
		_toggle_view(settings_view)
	settings_view.open_page(page)


# private methods

# into a view, or back to Documents when it's the one shown; fades through.
# Collapsed, it only opens: the sidebar comes back on what was clicked.
func _toggle_view(view : Control) -> void:
	_stop_outline_fade()
	var was_collapsed : bool = collapsed
	_expand()
	if was_collapsed and _shown_view == view:
		return
	if not _shown_view:
		_shown_view = documents_view
	var opening : bool = _shown_view != view
	var old : Control = _shown_view
	_shown_view = view if opening else documents_view
	_view_swap.play(self, _with_header(old), _with_header(_shown_view), opening, _on_view_shown.bind(view, opening))


# the new view is on screen (still see-through): fill it in
func _on_view_shown(view : Control, opening : bool) -> void:
	if view == file_picker and not opening:
		_picking_folder = false
	view_title.text = _view_titles().get(view, "")
	if view == file_picker and opening:
		file_picker.open(active_path, _picking_folder)
	elif view == settings_view and opening:
		region_kinds_panel.open(active_path, paths)


# the name keeps the view title's position, without padding under it
func _match_header_heights() -> void:
	var header_height : float = view_header.get_combined_minimum_size().y
	var name_height : float = current_file_label.name_label.get_combined_minimum_size().y
	file_header.custom_minimum_size.y = header_height
	current_file_label.custom_minimum_size.y = (header_height + name_height) / 2.0


func _show_dirty() -> void:
	var color : Color = get_theme_color("unsaved", "Documents")
	folder_panel.mark_unsaved(dirty_paths)
	open_files_tree.mark_unsaved(dirty_paths)
	for path : String in dirty_paths:
		if path in _shown_unsaved:
			unsaved_list.set_item_custom_fg_color(_shown_unsaved.find(path), color)
	current_file_label.set_unsaved(active_path in dirty_paths, color)


# ← on a Settings page goes back to its list
func _close_view() -> void:
	if _shown_view == settings_view and settings_view.back():
		return
	if _shown_view and _shown_view != documents_view:
		_toggle_view(_shown_view)


# a view comes with its header: the file header for Documents, the view
# title for the others
# always the newest active document: a fast switch lands on the right one
func _show_file_header() -> void:
	current_file_label.show_path(active_path)
	file_info_panel.show_file(active_path)
	file_info_panel.track(_active_editor)
	var warning : String = damaged_text(damaged.get(active_path, 0))
	current_file_label.set_warning(warning)
	file_info_panel.set_warning(warning)


# the warning for a file that isn't UTF-8 ("" when it is); the info strip
# shows it too
static func damaged_text(count : int) -> String:
	if count == 0:
		return ""
	return "Not UTF-8: saving replaces %d character%s with �" % [count, "" if count == 1 else "s"]


# Only the sidebar's outer corners are round: on the window's side (the
# edge facing the code fades), the top of the first box shown and the
# bottom of the last (the toolbar can be either end; alone, collapsed,
# both). Inner corners are square.
func _round_outer_corners() -> void:
	var boxes : Array[Control] = _shown_boxes()
	for box : Control in boxes:
		var base : String = "ToolsPanel" if box == tools_panel else "SidebarPanel"
		var edge : String = _edge_suffix(box == boxes.front(), box == boxes.back())
		var side : String = "" if edge == "Square" else ("Right" if on_right else "Left")
		box.theme_type_variation = base + edge + side


# While animating: the box's own copy of its style, the corners on one edge
# at `amount` of the theme's round (0 square, 1 round). Whoever ends the
# animation removes the override.
func _morph_corners(box : Control, top : bool, amount : float) -> void:
	var round_type : String = "ToolsPanel" if box == tools_panel else "PanelContainer"
	# from the theme itself: the box would answer with its own override
	var round_style : StyleBoxFlat = ThemeDB.get_project_theme().get_stylebox("panel", round_type)
	var radius : int = roundi(round_style.corner_radius_top_left * amount)
	var style : StyleBoxFlat = box.get_theme_stylebox("panel").duplicate()
	# only the outer one: the corner facing the code stays square
	var corner : Corner = (CORNER_TOP_RIGHT if on_right else CORNER_TOP_LEFT) if top else (CORNER_BOTTOM_RIGHT if on_right else CORNER_BOTTOM_LEFT)
	style.set_corner_radius(corner, radius)
	box.add_theme_stylebox_override("panel", style)


# the boxes shown, top to bottom
func _shown_boxes() -> Array[Control]:
	var boxes : Array[Control] = []
	for box : Control in [nav_panel, outline_panel]:
		if panels.visible and box.visible:
			boxes.append(box)
	if tools_panel.visible:
		boxes.insert(0 if tools_panel.get_index() == 0 else boxes.size(), tools_panel)
	return boxes


# the theme variation's edge: "" round top and bottom, "Top" / "Bottom"
# round there only, "Square" none
static func _edge_suffix(top : bool, bottom : bool) -> String:
	if top and bottom:
		return ""
	if top:
		return "Top"
	if bottom:
		return "Bottom"
	return "Square"


func _documents_shown() -> bool:
	return _shown_view in [null, documents_view]


func _outline_shown() -> bool:
	return outline_wanted and _documents_shown()


# a view swap or a slide takes over: the toggle's fade jumps to its end
func _stop_outline_fade() -> void:
	if not _outline_tween or not _outline_tween.is_running():
		return
	_outline_tween.kill()
	_end_outline_fade()
	outline_panel.visible = not collapsed and _outline_shown()


# Hide: the contents fade, then the empty panel shrinks away while the
# main panel grows. Show: the reverse. The saved divider is only borrowed.
func _fade_outline(shown : bool) -> void:
	_stop_outline_fade()
	_outline_offset = panels.split_offset
	_outline_separation = panels.get_theme_constant("separation")
	_outline_tween = create_tween()
	if shown:
		outline_pane.modulate.a = 0.0
		# shown first: the split only measures visible children
		outline_panel.visible = true
		_empty_outline()
		_set_outline_shrink(1.0)
		_outline_tween.tween_method(_set_outline_shrink, 1.0, 0.0, OUTLINE_SHRINK_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		# contents back still see-through, then they fade in
		_outline_tween.tween_callback(_end_outline_fade.bind(0.0))
		_outline_tween.tween_property(outline_pane, "modulate:a", 1.0, ViewSwap.IN_SECONDS)
	else:
		_outline_tween.tween_property(outline_pane, "modulate:a", 0.0, ViewSwap.OUT_SECONDS)
		_outline_tween.tween_callback(_empty_outline)
		_outline_tween.tween_method(_set_outline_shrink, 0.0, 1.0, OUTLINE_SHRINK_SECONDS).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
		_outline_tween.tween_callback(outline_panel.hide)
		_outline_tween.tween_callback(_end_outline_fade)


# hides the panel's contents, so it can shrink to its border; finds the
# divider for that (the split clamps it to the children's smallest)
func _empty_outline() -> void:
	outline_pane.visible = false
	# lay the split out now: a panel just shown isn't in its layout until
	# the next frame (no divider yet to clamp, the first show after starting hidden)
	panels.notification(Container.NOTIFICATION_SORT_CHILDREN)
	panels.split_offset = 1 << 20
	panels.clamp_split_offset()
	_outline_closed = panels.split_offset
	panels.split_offset = _outline_offset


# 0 = the panel at the saved divider, 1 = at its smallest, no gap
func _set_outline_shrink(progress : float) -> void:
	panels.split_offset = roundi(lerpf(_outline_offset, _outline_closed, progress))
	panels.add_theme_constant_override("separation", roundi(_outline_separation * (1.0 - progress)))
	# toolbar on top, the outline is the bottom box: the main panel's
	# bottom corners round as it takes its place
	if tools_panel.get_index() == 0:
		_morph_corners(nav_panel, false, progress)


# the divider, gap, corners and contents back as they were (the panel's own
# visibility is the caller's)
func _end_outline_fade(alpha : float = 1.0) -> void:
	panels.split_offset = _outline_offset
	panels.remove_theme_constant_override("separation")
	nav_panel.remove_theme_stylebox_override("panel")
	outline_pane.visible = true
	outline_pane.modulate.a = alpha


func _with_header(view : Control) -> Array[Control]:
	if view == documents_view:
		# a ternary would lose the array's type, so two returns
		if outline_wanted:
			return [file_header, view, outline_panel]
		return [file_header, view]
	return [view_header, view]


func _view_titles() -> Dictionary:
	return {
		file_picker: open_button.text + ("  Choose folder" if _picking_folder else "  Open file"),
		settings_view: settings_view.page_title() if settings_view.page() else settings_button.text + "  Settings",
		find_replace_view: find_replace_button.get_node("Pinnable").glyph + "  Find & Replace",
	}


func _shortcuts() -> Dictionary[String, Callable]:
	return {
		"find": _open_find,
		"new_document": new_requested.emit,
		"open_file": _toggle_view.bind(file_picker),
		"close_document": close_requested.emit,
		"print": print_requested.emit,
		"next_project": project_cycle_requested.emit.bind(1),
		"previous_project": project_cycle_requested.emit.bind(-1),
		"open_settings": _toggle_view.bind(settings_view),
		"toggle_indent": indent_toggle_requested.emit,
		"auto_indent": auto_indent_requested.emit,
		"go_to_line": go_to_line_requested.emit,
		"fold_all": fold_all_requested.emit,
		"unfold_all": unfold_all_requested.emit,
		"strip_trailing": strip_trailing_requested.emit,
		"toggle_sidebar": func(): collapse_requested.emit(not collapsed),
	}


# views live in the nav panel, so they need the sidebar open
func _expand() -> void:
	if collapsed:
		collapse_requested.emit(false)


func _open_find() -> void:
	_expand()
	if _shown_view == find_replace_view:
		find_replace_view.focus()
	else:
		_toggle_view(find_replace_view)


# New document, the templates (or a greyed "No templates yet"), the
# delete submenu, the folder. Read from disk each time it opens.
func _fill_new_menu() -> void:
	_template_names = Templates.names(templates_dir)
	_new_menu.clear()
	_delete_template_menu.clear()
	_new_menu.add_shortcut(KeybindSettings.shortcut_for("new_document"), NEW_DOCUMENT_ID)
	_new_menu.set_item_text(0, "New document")
	_new_menu.add_separator()
	for index : int in _template_names.size():
		_new_menu.add_item(_template_names[index], FIRST_TEMPLATE_ID + index)
		_delete_template_menu.add_item(_template_names[index], index)
	if _template_names.is_empty():
		_new_menu.add_item("No templates yet", NO_TEMPLATES_ID)
		_new_menu.set_item_disabled(-1, true)
	_new_menu.add_separator()
	_new_menu.add_submenu_node_item("Delete template", _delete_template_menu, DELETE_TEMPLATE_ID)
	_new_menu.set_item_disabled(-1, _template_names.is_empty())
	_new_menu.add_item("Open templates folder", OPEN_TEMPLATES_ID)


func _pinnables() -> Array[Pinnable]:
	var pinnables : Array[Pinnable] = []
	pinnables.assign(find_children("*", "", true, false).filter(func(node): return node is Pinnable))
	return pinnables


# rebuilds at the end of the frame: opening many files at once rebuilds once
func _refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_now.call_deferred()


func _refresh_now() -> void:
	_refresh_queued = false
	# an opened / closed file slides; a filter or project change doesn't
	var animate : bool = document_filter.text == _last_filter and _current_project == _last_project
	_last_filter = document_filter.text
	_last_project = _current_project
	open_files_tree.set_paths(_matching(paths), animate)
	if folder_panel.visible:
		folder_panel.filter(document_filter.text)
	_shown_unsaved = _matching(unsaved_ids)
	unsaved_list.clear()
	for id : String in _shown_unsaved:
		unsaved_list.add_item(id)
	unsaved_section.visible = not _shown_unsaved.is_empty()
	reveal(active_path)


func _matching(candidates : Array[String]) -> Array[String]:
	var query : String = document_filter.text
	var matches : Array[String] = []
	matches.assign(candidates.filter(func(path : String): return path in _project_paths and (query.is_empty() or path.containsn(query))))
	return matches
