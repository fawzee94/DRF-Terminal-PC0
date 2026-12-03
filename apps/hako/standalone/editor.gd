class_name StandaloneEditor
extends Control

# constants
const SIDE_GAP : int = 8
# collapse / expand: the editor's edge glides, the panel fades
const SIDEBAR_SLIDE_SECONDS : float = 0.5
# after the splash, the whole app fades in
const APP_FADE_SECONDS : float = 0.6
# Ctrl+P writes the page here and the browser opens its print dialog
const PRINT_DIR : String = "user://print"
# how often the running app looks for a second launch's paths
const INBOX_POLL_SECONDS : float = 0.5
# idle, the main loop sleeps this long per turn (it doesn't wake early for
# a key): ~60 turns a second focused, ~10 in the background
const FOCUSED_SLEEP_USEC : int = 16667
const BACKGROUND_SLEEP_USEC : int = 100000

# regular variables
@onready var layout : SplitMemory = $Layout
@onready var sidebar_margin : Control = $Layout/SidebarMargin
@onready var sidebar : Sidebar = $Layout/SidebarMargin/Sidebar
@onready var editor_margin : MarginContainer = $Layout/EditorMargin
@onready var editor_area : Control = $Layout/EditorMargin/EditorArea
@onready var edge_fade : EdgeFade = $Layout/EditorMargin/EdgeFade
var document_manager : DocumentManager
var _sidebar_width : float
var _sidebar_right : bool = false
var _toolbar_top : bool = false
# 0 = expanded, 1 = collapsed; in between the sidebar floats at full height
var _slide : float = 0.0
var _slide_tween : Tween
# documents fade through like a view (the content-change standard)
var _document_swap : ViewSwap = ViewSwap.new()
# file name + caret info beside the collapsed toolbar
var info_strip : InfoStrip = InfoStrip.new()
# Ctrl+G: a line number field over the code
var go_to_line : GoToLinePopup = GoToLinePopup.new()
# and it fades through on a new document, like the sidebar's header
var _strip_swap : ViewSwap = ViewSwap.new()
# false while _ready restores the session (is_node_ready() is already true then)
var _started : bool = false
# the file actions' Delete goes here; the check swaps it for a plain delete
var trash : Callable = func(path : String) -> Error: return FileOps.trash(path)
# One window: a second launch hands its paths to the running app and
# quits. Real windows only (the headless checks build editors too); the
# check turns it on with a folder of its own and a `leave` that doesn't quit.
var one_window : bool = DisplayServer.get_name() != "headless"
var single_instance : SingleInstance = SingleInstance.new("user://")
var leave : Callable = func() -> void: get_tree().quit()
var _inbox_timer : Timer = Timer.new()
# where templates are kept; the check swaps it for a temp folder
var templates_dir : String = Templates.FOLDER:
	set(value):
		templates_dir = value
		# the sidebar lists them in the new menu
		sidebar.templates_dir = value

# static methods

# Why a new file can't be saved as `name` in `dir`; "" when it can.
static func name_problem(dir : String, name : String) -> String:
	if name.strip_edges().is_empty():
		return "Type a file name"
	if "/" in name:
		return "No / in the name"
	var path : String = dir.path_join(name)
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		return "%s already exists" % name
	return ""

# overridden built-in virtual methods:

func _ready() -> void:
	if one_window and single_instance.other_running():
		# not set up while handing over: no input meanwhile
		set_process_input(false)
		if await _handed_over():
			return
		set_process_input(true)
	if one_window:
		single_instance.claim()
	document_manager = DocumentManager.new(editor_area)
	document_manager.document_opened.connect(sidebar.add_document)
	document_manager.document_closed.connect(sidebar.remove_document)
	document_manager.document_closed.connect(_update_outline.unbind(1))
	document_manager.projects_changed.connect(_on_projects_changed)
	document_manager.folders_created.connect(_on_folders_created)

	sidebar.new_requested.connect(_on_new_requested)
	sidebar.new_project_requested.connect(document_manager.new_project)
	sidebar.project_selected.connect(document_manager.switch_project)
	sidebar.project_cycle_requested.connect(document_manager.cycle_project)
	sidebar.project_close_requested.connect(_close_project)
	sidebar.project_rename_requested.connect(document_manager.rename_project)
	sidebar.folder_project_requested.connect(document_manager.new_folder_project)
	sidebar.project_option_changed.connect(document_manager.set_project_option)
	sidebar.hidden_extensions_requested.connect(_ask_hidden_extensions)
	sidebar.file_open_requested.connect(_on_file_open_requested)
	sidebar.save_requested.connect(_on_save_requested)
	sidebar.save_as_requested.connect(_on_save_as_requested)
	sidebar.save_as_template_requested.connect(_on_save_as_template_requested)
	sidebar.new_from_template_requested.connect(_new_from_template)
	sidebar.template_delete_requested.connect(_confirm_template_delete)
	sidebar.templates_folder_requested.connect(_open_templates_folder)
	sidebar.close_requested.connect(_on_close_requested)
	sidebar.document_selected.connect(document_manager.switch_to)
	sidebar.document_close_requested.connect(_close_document)
	sidebar.documents_close_requested.connect(_close_documents)
	sidebar.indent_toggle_requested.connect(_on_indent_toggle_requested)
	sidebar.auto_indent_requested.connect(document_manager.auto_indent)
	sidebar.fold_all_requested.connect(document_manager.fold_all)
	sidebar.go_to_line_requested.connect(_open_go_to_line)
	sidebar.print_requested.connect(_print_active)
	add_child(go_to_line)
	sidebar.unfold_all_requested.connect(document_manager.unfold_all)
	sidebar.strip_trailing_requested.connect(document_manager.strip_trailing)
	sidebar.set_region_kind_settings(document_manager.region_kind_settings)
	sidebar.region_kinds_changed.connect(document_manager.apply_region_kinds)
	sidebar.set_general_settings(document_manager.general_settings)
	sidebar.general_settings_changed.connect(document_manager.apply_general_settings)
	sidebar.general_settings_changed.connect(_on_general_settings_changed)
	sidebar.set_syntax_settings(document_manager.syntax_settings)
	sidebar.syntax_changed.connect(document_manager.apply_syntax)
	sidebar.collapse_requested.connect(_on_collapse_requested)
	sidebar.untitled_dropped.connect(_ask_name_and_save)
	sidebar.file_action_requested.connect(_on_file_action_requested)
	layout.resized.connect(_place_collapsed_sidebar)
	# the code area settles after the gaps change: the strip's end follows it
	editor_area.resized.connect(_place_info_strip)
	sidebar_margin.minimum_size_changed.connect(_place_collapsed_sidebar)
	document_manager.external_change_detected.connect(_on_external_change_detected)
	document_manager.document_switched.connect(_on_document_switched)
	document_manager.dirty_changed.connect(sidebar.set_dirty)
	document_manager.encoding_changed.connect(sidebar.set_damaged)
	document_manager.encoding_changed.connect(_on_encoding_changed)
	document_manager.dirty_changed.connect(_on_dirty_changed)
	# drawn over the editor like the floating toolbar; shown while collapsed
	info_strip.hide()
	info_strip.z_index = 1
	add_child(info_strip)

	document_manager.restore_session()
	_on_projects_changed()
	open_paths(CommandLine.paths())
	if one_window:
		_inbox_timer.wait_time = INBOX_POLL_SECONDS
		_inbox_timer.timeout.connect(_on_inbox_timer_timeout)
		add_child(_inbox_timer)
		_inbox_timer.start()
	_update_indent_button()
	get_tree().auto_accept_quit = false
	# false: the saved split offset already belongs to the saved side
	_set_sidebar_side(document_manager.general_settings.get_value("sidebar_right"), false)
	_set_toolbar_top(document_manager.general_settings.get_value("toolbar_top"))
	# deferred: the split must size the sidebar first, its width is kept
	if _load_collapsed():
		_set_sidebar_collapsed.call_deferred(true, false)
	_started = true
	# every button in the app lifts when hovered, squishes when pressed
	PointerFeel.watch(self)
	_fade_in_app()


func _input(event : InputEvent) -> void:
	# exact: Ctrl+Shift+S (Save as) must not also count as Ctrl+S
	if event.is_action_pressed("save", false, true):
		get_viewport().set_input_as_handled()
		_on_save_requested()
	elif event.is_action_pressed("save_as", false, true):
		get_viewport().set_input_as_handled()
		_on_save_as_requested()
	elif event.is_action_pressed("zoom_in", true):
		_zoom(1)
	elif event.is_action_pressed("zoom_out", true):
		_zoom(-1)
	elif event.is_action_pressed("zoom_reset"):
		_zoom(0)
	elif event.is_action_pressed("toggle_fullscreen", false, true):
		get_viewport().set_input_as_handled()
		_toggle_fullscreen()
	elif _is_ctrl_wheel_over_code(event):
		_zoom(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)


func _notification(what : int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# closed mid handover: nothing set up, nothing to save
		if document_manager == null:
			leave.call()
			return
		_quit_after_unsaved([])
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		OS.low_processor_usage_mode_sleep_usec = FOCUSED_SLEEP_USEC
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		OS.low_processor_usage_mode_sleep_usec = BACKGROUND_SLEEP_USEC


# signal firing

# a second launch's requests: its paths, then this window comes forward
func _on_inbox_timer_timeout() -> void:
	var requests : Array[Array] = single_instance.take_inbox()
	for request : Array in requests:
		var paths : Array[String] = []
		paths.assign(request)
		open_paths(paths)
	if not requests.is_empty():
		_come_forward()


func _on_collapse_requested(collapsed : bool) -> void:
	_set_sidebar_collapsed(collapsed)
	_save_collapsed(collapsed)


func _on_general_settings_changed() -> void:
	_set_sidebar_side(document_manager.general_settings.get_value("sidebar_right"), true)
	_set_toolbar_top(document_manager.general_settings.get_value("toolbar_top"))
	# the minimap may have been switched or resized
	_place_info_strip()


func _on_new_requested() -> void:
	document_manager.new_document()


func _on_save_requested() -> void:
	_save_then(document_manager.active_path, func(_path): pass)


# Untitled has no file yet: Save as is just Save
func _on_save_as_requested() -> void:
	if document_manager.needs_save_path():
		_on_save_requested()
		return
	var path : String = document_manager.active_path
	_show_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, _save_as_picked.bind(path), path)


func _save_as_picked(new_path : String, old_path : String) -> void:
	if new_path == old_path:
		_save_in_place(func() -> void: pass)
	else:
		_replace_then(new_path, document_manager.save_as.bind(new_path))


# Saving onto a file open in another tab: that tab closes for this one (two
# tabs on one file would fight). Its unsaved edits are asked about first.
func _replace_then(path : String, save : Callable) -> void:
	if not path in document_manager.code_edits:
		save.call()
		return
	var replace : Callable = func() -> void:
		document_manager.close_document(path)
		save.call()
	if not document_manager.is_dirty(path):
		replace.call()
		return
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "%s has unsaved changes. Overwrite them?" % path.get_file()
	dialog.ok_button_text = "Overwrite"
	dialog.confirmed.connect(replace)
	_show_dialog(dialog)


# Named after the file (stem selected, ready to retype); Untitled: empty.
func _on_save_as_template_requested() -> void:
	var id : String = document_manager.active_path
	if id.is_empty():
		return
	var start : String = id.get_file() if id.is_absolute_path() else ""
	var field : LineEdit = _ask_name("Save as template", "Save", start, Templates.name_problem, _save_template.bind(document_manager.code_edits[id].text))
	field.select(0, FileOps.split_name(start, false)[0].length())


# A template of that name is replaced only after asking.
func _save_template(name : String, text : String) -> void:
	var save : Callable = func() -> void:
		var failed : Array[String] = []
		if Templates.save(templates_dir, name, text) != OK:
			failed.append(name)
		_report_failed("save the template", failed)
	if not Templates.exists(templates_dir, name):
		save.call()
		return
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "Template %s exists. Replace it?" % name
	dialog.ok_button_text = "Replace"
	dialog.confirmed.connect(save)
	_show_dialog(dialog)


# An Untitled with the template's text and extension (its syntax).
func _new_from_template(template_name : String) -> void:
	document_manager.new_document(Templates.text_of(templates_dir, template_name), FileOps.split_name(template_name, false)[1])


func _confirm_template_delete(template_name : String) -> void:
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "Delete template %s?" % template_name
	dialog.ok_button_text = "Move to trash"
	dialog.confirmed.connect(func() -> void:
		var failed : Array[String] = []
		if trash.call(templates_dir.path_join(template_name)) != OK:
			failed.append(template_name)
		_report_failed("delete the template", failed)
	)
	_show_dialog(dialog)


# made first, so the file manager has something to open
func _open_templates_folder() -> void:
	DirAccess.make_dir_recursive_absolute(templates_dir)
	OS.shell_open(ProjectSettings.globalize_path(templates_dir))


func _on_close_requested() -> void:
	_close_document(document_manager.active_path)


func _on_indent_toggle_requested() -> void:
	document_manager.toggle_indent_style()
	_update_indent_button()


func _on_document_switched(path : String) -> void:
	# untyped: a closed document's editor may already be freed
	var old : Variant = edge_fade.target
	var new_edit : CodeEdit = document_manager.code_edits.get(path)
	edge_fade.target = new_edit
	# not while starting up: the whole app fades in then
	if old != new_edit and new_edit and _started:
		_swap_document(old, new_edit)
	sidebar.set_active_editor(document_manager.code_edits.get(path))
	_update_outline()
	sidebar.reveal(path)
	if info_strip.visible and _started:
		_strip_swap.play(self, [info_strip], [info_strip], true, _show_strip_file)
	else:
		_show_strip_file()
	_place_info_strip()
	_update_indent_button()


# Godot can't print: the browser's print dialog does (and makes PDFs)
func _print_active() -> void:
	var code_edit : CodeEdit = document_manager.code_edits.get(document_manager.active_path)
	if not code_edit:
		return
	var title : String = document_manager.active_path.get_file()
	DirAccess.make_dir_recursive_absolute(PRINT_DIR)
	var path : String = PRINT_DIR.path_join(title.validate_filename() + ".html")
	var dark : bool = document_manager.general_settings.get_value("print_dark")
	FileAccess.open(path, FileAccess.WRITE).store_string(PrintPage.html(code_edit, title, dark))
	OS.shell_open(ProjectSettings.globalize_path(path))


# at the top centre of the code
func _open_go_to_line() -> void:
	var code_edit : CodeEdit = document_manager.code_edits.get(document_manager.active_path)
	if not code_edit:
		return
	var area : Rect2 = editor_area.get_global_rect()
	var at : Vector2 = Vector2(area.get_center().x - GoToLinePopup.WIDTH / 2.0, area.position.y + SIDE_GAP)
	go_to_line.open(code_edit, Vector2i(at))


func _on_dirty_changed(path : String, dirty : bool) -> void:
	if path == document_manager.active_path:
		info_strip.set_unsaved(dirty)


func _on_projects_changed() -> void:
	sidebar.show_projects(document_manager.projects.to_data(), document_manager.projects.current)
	# An empty project shows no file.
	if document_manager.active_path.is_empty():
		_on_document_switched("")


func _on_folders_created(path : String, folders : Array[String]) -> void:
	var notice : AcceptDialog = AcceptDialog.new()
	notice.dialog_text = "Created %s for %s:\n%s" % ["a folder" if folders.size() == 1 else "folders", path.get_file(), "\n".join(folders)]
	_show_dialog(notice)


func _on_file_open_requested(path : String) -> void:
	if path in document_manager.code_edits or not _looks_binary(path):
		document_manager.open_file(path)
		return

	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "%s doesn't look like a text file.\nOpen anyway?" % path.get_file()
	dialog.ok_button_text = "Open anyway"
	dialog.confirmed.connect(document_manager.open_file.bind(path))
	_show_dialog(dialog)


func _on_external_change_detected(path : String) -> void:
	if not document_manager.is_dirty(path):
		_ask_reload(path)
		return

	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "%s changed on disk and has unsaved edits.\nReload from disk (discard edits) or overwrite with your edits?" % path.get_file()
	dialog.ok_button_text = "Overwrite"
	dialog.get_cancel_button().text = "Reload"
	dialog.confirmed.connect(document_manager.overwrite_active)
	dialog.canceled.connect(document_manager.reload_active)
	_show_dialog(dialog)


# regular methods

# paths from the command line, after the session, through the Open path;
# the last one ends up active
func open_paths(paths : Array[String]) -> void:
	for path : String in paths:
		if FileAccess.file_exists(path):
			_on_file_open_requested(path)
		elif DirAccess.dir_exists_absolute(path):
			document_manager.open_folder(path)
		else:
			# not made yet: an empty document there, the first save makes it
			document_manager.open_file(path)


# private methods

# Another instance is running: hand it this launch's paths and wait for it
# to take them. True when it did (this one leaves); false when nobody took
# them (a stale lock, dropped: this one starts after all).
func _handed_over() -> bool:
	var request : String = single_instance.send(CommandLine.paths())
	var waited : float = 0.0
	while waited < SingleInstance.HANDOVER_SECONDS:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
		if not FileAccess.file_exists(request):
			leave.call()
			return true
	single_instance.drop_stale(request)
	return false


# Wayland compositors may refuse the focus: the attention hint stays
func _come_forward() -> void:
	DisplayServer.window_move_to_foreground()
	DisplayServer.window_request_attention()

# collapsed, the sidebar leaves the split (so the editor gets the full width)
# and floats bottom-left (top-left: toolbar on top) as this node's last child: drawn over the editor,
# clicked first. Expanded, it goes back to the split's left side.
func _set_sidebar_collapsed(collapsed : bool, animate : bool = true) -> void:
	if animate:
		_start_slide(collapsed)
	else:
		_finish_slide(collapsed)


# floats the sidebar at full height over the editor and tweens toward
# `collapsed`, from wherever a slide in progress is
func _start_slide(collapsed : bool) -> void:
	if _slide_tween:
		_slide_tween.kill()
	if sidebar_margin.get_parent() == layout:
		_sidebar_width = sidebar_margin.size.x
		sidebar_margin.reparent(self)
	# drawn above the top_level edge fade, which otherwise covers it
	sidebar_margin.z_index = 1
	sidebar.set_collapsed(collapsed)
	sidebar.show_panels_for_slide()
	if not collapsed:
		info_strip.fade(false)
	var target : float = 1.0 if collapsed else 0.0
	if is_equal_approx(_slide, target):
		_finish_slide(collapsed)
		return
	# this frame already: the editor would flash at full width
	_apply_slide(_slide)
	# in-out: starts and settles gently, steady in the middle
	_slide_tween = create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_slide_tween.tween_method(_apply_slide, _slide, target, SIDEBAR_SLIDE_SECONDS * absf(target - _slide))
	_slide_tween.finished.connect(_finish_slide.bind(collapsed))
	_place_collapsed_sidebar()


# one step of the slide: the editor's gap on the sidebar side, the panel's
# alpha, the toolbar's corners
func _apply_slide(progress : float) -> void:
	_slide = progress
	var expanded_gap : float = _sidebar_width + layout.get_theme_constant("separation")
	var side : String = "margin_right" if _sidebar_right else "margin_left"
	editor_margin.add_theme_constant_override(side, roundi(lerpf(expanded_gap, SIDE_GAP, progress)))
	# the code makes room for the bar as it comes over it
	editor_margin.add_theme_constant_override(_bar_side(), roundi(lerpf(SIDE_GAP, _collapsed_bar_height(), progress)))
	sidebar.set_slide(progress)


# the layout at rest, collapsed or expanded
func _finish_slide(collapsed : bool) -> void:
	_slide_tween = null
	_slide = 1.0 if collapsed else 0.0
	sidebar.set_panels_alpha(1.0)
	if collapsed and sidebar_margin.get_parent() == layout:
		_sidebar_width = sidebar_margin.size.x
		sidebar_margin.reparent(self)
	elif not collapsed and sidebar_margin.get_parent() == self:
		sidebar_margin.reparent(layout)
		layout.move_child(sidebar_margin, _sidebar_index())
	# z_index: drawn above the top_level edge fade, which otherwise covers it
	sidebar_margin.z_index = 1 if collapsed else 0
	sidebar.set_collapsed(collapsed)
	_update_editor_gap()
	_place_collapsed_sidebar()
	if collapsed != info_strip.visible:
		info_strip.fade(collapsed)


# Starts see-through; the fade waits two frames, the slow ones right after
# startup (restore, first parse) would otherwise skip most of it.
func _fade_in_app() -> void:
	modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE).tween_property(self, "modulate:a", 1.0, APP_FADE_SECONDS)


# DocumentManager already swapped them: put the old one back on screen and
# let ViewSwap fade it out. Keys typed meanwhile go nowhere (dropped).
# Focus moves to the new one only if it was on the old one or nowhere
# (arrowing through the Open files tree keeps it). A closed one is gone:
# only the fade-in.
func _swap_document(old : Variant, new_edit : CodeEdit) -> void:
	_document_swap.finish()
	var shown : Array[Control] = []
	if is_instance_valid(old) and not old.is_queued_for_deletion():
		shown.append(old)
	var focus_owner : Control = get_viewport().gui_get_focus_owner()
	var focus_follows : bool = focus_owner == null or focus_owner in shown
	new_edit.visible = false
	for control : Control in shown:
		control.visible = true
		control.release_focus()
	_document_swap.play(self, shown, [new_edit], true, func() -> void:
		if focus_follows:
			new_edit.grab_focus())


# right: the sidebar is the split's second child, its outer gap on the right.
# convert_offset: Godot measures the offset from the sidebar's side
# (left: width = offset, right: width = -offset), so a switch flips its sign.
func _set_sidebar_side(right : bool, convert_offset : bool) -> void:
	if right == _sidebar_right:
		return
	_sidebar_right = right
	sidebar.set_side(right)
	if sidebar_margin.get_parent() == layout:
		layout.move_child(sidebar_margin, _sidebar_index())
	sidebar_margin.add_theme_constant_override("margin_left", 0 if right else SIDE_GAP)
	sidebar_margin.add_theme_constant_override("margin_right", SIDE_GAP if right else 0)
	if convert_offset:
		layout.split_offset = -layout.split_offset
		layout.save()
	_update_editor_gap()
	_place_collapsed_sidebar()


# the code never touches the window's left edge: a gap there unless the
# sidebar sits in between. Collapsed on the right, the toolbar's side too.
# Collapsed, the code also clears the floating bar (top or bottom).
func _update_editor_gap() -> void:
	var left : bool = _sidebar_right or sidebar.collapsed
	var right : bool = _sidebar_right and sidebar.collapsed
	var bar_gap : int = roundi(_collapsed_bar_height()) if sidebar.collapsed else SIDE_GAP
	editor_margin.add_theme_constant_override("margin_left", SIDE_GAP if left else 0)
	editor_margin.add_theme_constant_override("margin_right", SIDE_GAP if right else 0)
	editor_margin.add_theme_constant_override("margin_top", bar_gap if _toolbar_top else SIDE_GAP)
	editor_margin.add_theme_constant_override("margin_bottom", SIDE_GAP if _toolbar_top else bar_gap)


func _bar_side() -> String:
	return "margin_top" if _toolbar_top else "margin_bottom"


# the floating toolbar with its margins: the editor's top gap under it
func _collapsed_bar_height() -> float:
	return sidebar.tools_panel.get_combined_minimum_size().y + sidebar_margin.get_theme_constant("margin_top") + sidebar_margin.get_theme_constant("margin_bottom")


func _set_toolbar_top(top : bool) -> void:
	if top == _toolbar_top:
		return
	_toolbar_top = top
	sidebar.set_toolbar_top(top)
	_update_editor_gap()
	_place_collapsed_sidebar()


func _sidebar_index() -> int:
	return 1 if _sidebar_right else 0


func _place_collapsed_sidebar() -> void:
	if sidebar_margin.get_parent() != self:
		return
	# full height while sliding, just the toolbar at rest
	var height : float = layout.size.y if _slide_tween else sidebar_margin.get_combined_minimum_size().y
	sidebar_margin.size = Vector2(_sidebar_width, height)
	var x : float = layout.size.x - _sidebar_width if _sidebar_right else 0.0
	var y : float = 0.0 if _toolbar_top else layout.size.y - height
	sidebar_margin.position = layout.position + Vector2(x, y)
	# at rest the bar can still change height (a pin wrapping to a second row)
	if not _slide_tween:
		_update_editor_gap()
		_place_info_strip()


# in the band the editor left free: beside the bar, over the bar's own row
func _place_info_strip() -> void:
	var bar : Rect2 = Rect2(sidebar_margin.position, sidebar_margin.size)
	var top : int = sidebar_margin.get_theme_constant("margin_top")
	var bottom : int = sidebar_margin.get_theme_constant("margin_bottom")
	var layout_rect : Rect2 = Rect2(layout.position, layout.size)
	var start : float = layout_rect.position.x + SIDE_GAP if _sidebar_right else bar.end.x + SIDE_GAP
	var end : float = bar.position.x - SIDE_GAP if _sidebar_right else layout_rect.end.x - SIDE_GAP
	end = minf(end, _minimap_start() - SIDE_GAP)
	info_strip.position = Vector2(start, bar.position.y + top)
	info_strip.size = Vector2(maxf(end - start, 0.0), bar.size.y - top - bottom)


# where the active document's minimap starts (its code's right edge with
# no minimap), in this node's space; INF without a document
func _minimap_start() -> float:
	var code_edit : CodeEdit = document_manager.code_edits.get(document_manager.active_path)
	if not code_edit:
		return INF
	var right : float = code_edit.get_global_rect().end.x - global_position.x
	right -= code_edit.get_theme_stylebox("normal").get_margin(SIDE_RIGHT)
	# Godot draws the minimap left of the scrollbar, when that takes space
	var scroll_bar : VScrollBar = code_edit.get_v_scroll_bar()
	if scroll_bar.visible:
		right -= scroll_bar.size.x
	if code_edit.minimap_draw:
		right -= code_edit.minimap_width
	return right


func _show_strip_file() -> void:
	var path : String = document_manager.active_path
	info_strip.show_file(path, document_manager.code_edits.get(path))
	info_strip.set_unsaved(document_manager.is_dirty(path))
	info_strip.set_warning(Sidebar.damaged_text(document_manager.damaged_count(path)))


func _on_encoding_changed(path : String, _damaged : int) -> void:
	if path == document_manager.active_path:
		info_strip.set_warning(Sidebar.damaged_text(document_manager.damaged_count(path)))


# the outline shows the active document; none open → empty
func _update_outline() -> void:
	var path : String = document_manager.active_path
	var code_edit : CodeEdit = document_manager.code_edits.get(path)
	var parser : RegionParser = document_manager.attachment.editor_parser.get(code_edit)
	sidebar.set_outline_document(code_edit, parser, path.get_extension())


func _load_collapsed() -> bool:
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	return config.get_value("sidebar", "collapsed", false)


func _save_collapsed(collapsed : bool) -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SplitMemory.SETTINGS_PATH)
	config.set_value("sidebar", "collapsed", collapsed)
	config.save(SplitMemory.SETTINGS_PATH)


func _zoom(step : int) -> void:
	get_viewport().set_input_as_handled()
	sidebar.zoom_code(step)


func _toggle_fullscreen() -> void:
	var fullscreen : bool = get_window().mode == Window.MODE_FULLSCREEN
	get_window().mode = Window.MODE_WINDOWED if fullscreen else Window.MODE_FULLSCREEN


func _is_ctrl_wheel_over_code(event : InputEvent) -> bool:
	if not event is InputEventMouseButton or not event.pressed or not event.ctrl_pressed:
		return false
	if event.button_index != MOUSE_BUTTON_WHEEL_UP and event.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return false
	return editor_area.get_global_rect().has_point(event.position)


func _looks_binary(path : String) -> bool:
	var file : FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	return file.get_buffer(8192).has(0)


func _ask_reload(path : String) -> void:
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "%s changed on disk.\nReload it?" % path.get_file()
	dialog.ok_button_text = "Reload"
	dialog.get_cancel_button().text = "Keep mine"
	dialog.confirmed.connect(document_manager.reload_active)
	dialog.canceled.connect(document_manager.keep_active)
	_show_dialog(dialog)


func _close_document(path : String) -> void:
	_confirm_unsaved(path, document_manager.close_document)


# on_done runs only if every file got closed (no Cancel).
func _close_documents(paths : Array[String], on_done : Callable = func(): pass) -> void:
	if paths.is_empty():
		on_done.call()
		return

	_confirm_unsaved(paths[0], func(path : String):
		document_manager.close_document(path)
		_close_documents(paths.slice(1), on_done)
	)


func _close_project(index : int) -> void:
	var paths : Array[String] = []
	paths.assign(document_manager.projects.projects[index].paths)
	_close_documents(paths, document_manager.remove_project.bind(index))


func _quit_after_unsaved(handled : Array[String]) -> void:
	for path : String in document_manager.dirty_paths():
		if not path in handled:
			_confirm_unsaved(path, func(final_path : String):
				handled.append(final_path)
				_quit_after_unsaved(handled)
			)
			return

	document_manager.save_session()
	sidebar.forget_closed_folders()
	single_instance.release()
	get_tree().quit()


func _confirm_unsaved(path : String, on_done : Callable) -> void:
	if not document_manager.is_dirty(path):
		on_done.call(path)
		return

	document_manager.switch_to(path)
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "Save changes to %s before closing?" % path.get_file()
	dialog.ok_button_text = "Save"
	dialog.add_button("Don't Save", true, "discard")
	dialog.confirmed.connect(_save_then.bind(path, on_done))
	dialog.custom_action.connect(func(_action : StringName):
		dialog.hide()
		on_done.call(path)
	)
	_show_dialog(dialog)


# Small "Save in <folder>" dialog for an Untitled doc dropped on a folder.
func _ask_name_and_save(id : String, dir : String) -> void:
	var field : LineEdit = _ask_name("Save in %s" % dir.get_file(), "Save", "", func(text : String) -> String: return name_problem(dir, text), func(text : String) -> void:
		document_manager.switch_to(id)
		document_manager.save_as(dir.path_join(text))
	)
	field.placeholder_text = "name.txt"


# The folder panel's menu: keys are tree keys (folders end in "/").
func _on_file_action_requested(action : String, keys : Array[String], target : String) -> void:
	match action:
		"copy", "move":
			_paste(keys, target, action == "move")
		"duplicate":
			for key : String in keys:
				_paste([key] as Array[String], key.trim_suffix("/").get_base_dir(), false)
		"rename":
			_ask_rename(keys[0])
		"set_extension":
			_ask_extension(keys)
		"delete":
			_confirm_delete(keys)


# Copies or moves into `dir`; a clash gets a copy name. Open tabs follow a move.
func _paste(keys : Array[String], dir : String, is_cut : bool) -> void:
	var failed : Array[String] = []
	for pair : Array in FileOps.paste_plan(keys, dir, FileOps.names_in(dir), is_cut):
		var error : Error = _move(pair[0], pair[1]) if is_cut else FileOps.copy_tree(pair[0], pair[1])
		if error != OK:
			failed.append(pair[0])
	_report_failed("paste", failed)
	sidebar.refresh_folder()


func _ask_rename(key : String) -> void:
	var path : String = key.trim_suffix("/")
	var dir : String = path.get_base_dir()
	var field : LineEdit = _ask_name("Rename", "Rename", path.get_file(), func(text : String) -> String: return name_problem(dir, text), func(text : String) -> void:
		var failed : Array[String] = []
		if _move(path, dir.path_join(text)) != OK:
			failed.append(path)
		_report_failed("rename", failed)
		sidebar.refresh_folder()
	)
	# the name without its extension is selected, ready to type over
	field.select(0, FileOps.split_name(path.get_file(), key.ends_with("/"))[0].length())


# The files among the keys get one new extension (folders are skipped).
func _ask_extension(keys : Array[String]) -> void:
	var files : Array[String] = []
	files.assign(keys.filter(func(key : String) -> bool: return not key.ends_with("/")))
	var extensions : Array = files.map(func(path : String) -> String: return FileOps.split_name(path.get_file(), false)[1])
	var shared : String = extensions[0] if extensions.all(func(extension : String) -> bool: return extension == extensions[0]) else ""
	_ask_name("Set extension", "Set", shared, extension_problem.bind(files), func(text : String) -> void:
		var failed : Array[String] = []
		for path : String in files:
			var new_path : String = path.get_base_dir().path_join(FileOps.with_extension(path.get_file(), _clean_extension(text)))
			if new_path != path and _move(path, new_path) != OK:
				failed.append(path)
		_report_failed("set the extension of", failed)
		sidebar.refresh_folder()
	)


# Always asked; unsaved open files are named. Their tabs close first.
func _confirm_delete(keys : Array[String]) -> void:
	var paths : Array[String] = []
	paths.assign(keys.map(func(key : String) -> String: return key.trim_suffix("/")))
	var open : Array[String] = []
	open.assign(document_manager.code_edits.keys().filter(func(open_path : String) -> bool: return paths.any(func(path : String) -> bool: return FileOps.is_inside(open_path, path))))
	var unsaved : Array = open.filter(document_manager.is_dirty)
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.title = "Delete"
	dialog.ok_button_text = "Move to trash"
	dialog.dialog_text = "Move to the trash?\n" + "\n".join(keys.map(func(key : String) -> String: return key.trim_suffix("/").get_file() + ("/" if key.ends_with("/") else "")))
	if not unsaved.is_empty():
		dialog.dialog_text += "\n\nThese have unsaved changes, they'll be lost:\n" + "\n".join(unsaved.map(func(path : String) -> String: return path.get_file()))
	dialog.confirmed.connect(func() -> void:
		for path : String in open:
			document_manager.close_document(path)
		var failed : Array[String] = []
		failed.assign(paths.filter(func(path : String) -> bool: return trash.call(path) != OK))
		_report_failed("move to the trash", failed)
		sidebar.refresh_folder()
	)
	_show_dialog(dialog)


# Why the files can't take this extension, or "" when they can.
static func extension_problem(text : String, files : Array[String]) -> String:
	var extension : String = _clean_extension(text)
	if "/" in extension:
		return "No / in the extension"
	var planned : Array[String] = []
	for path : String in files:
		var new_path : String = path.get_base_dir().path_join(FileOps.with_extension(path.get_file(), extension))
		if new_path in planned:
			return "Two files would be %s" % new_path.get_file()
		planned.append(new_path)
		if new_path != path and (FileAccess.file_exists(new_path) or DirAccess.dir_exists_absolute(new_path)):
			return "%s already exists" % new_path.get_file()
	return ""


# "  .md " -> "md"
static func _clean_extension(text : String) -> String:
	return text.strip_edges().trim_prefix(".")


# Moves on disk; open tabs follow.
func _move(old : String, new : String) -> Error:
	var error : Error = FileOps.move(old, new)
	if error == OK:
		document_manager.move_path(old, new)
	return error


func _report_failed(verb : String, paths : Array[String]) -> void:
	if paths.is_empty():
		return
	var notice : AcceptDialog = AcceptDialog.new()
	notice.dialog_text = "Couldn't %s:\n%s" % [verb, "\n".join(paths.map(func(path : String) -> String: return path.get_file()))]
	_show_dialog(notice)


# A dialog with one name field and a dim reason under it; OK (and Enter)
# only while `problem` has nothing to say. Returns the field, for the
# caller to fill in placeholder / selection.
func _ask_name(title : String, ok_text : String, start : String, problem : Callable, on_ok : Callable) -> LineEdit:
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.title = title
	dialog.ok_button_text = ok_text
	var field : LineEdit = LineEdit.new()
	field.text = start
	field.custom_minimum_size.x = 260
	var reason : Label = Label.new()
	reason.theme_type_variation = &"DimLabel"
	var box : VBoxContainer = VBoxContainer.new()
	box.add_child(field)
	box.add_child(reason)
	dialog.add_child(box)
	var ok : Callable = func() -> void:
		dialog.hide()
		on_ok.call(field.text)
	var check : Callable = func(_text : String = "") -> void:
		reason.text = problem.call(field.text)
		dialog.get_ok_button().disabled = not reason.text.is_empty()
	field.text_changed.connect(check)
	field.text_submitted.connect(func(_text : String) -> void:
		if problem.call(field.text).is_empty():
			ok.call()
	)
	dialog.confirmed.connect(ok)
	check.call()
	_show_dialog(dialog)
	field.grab_focus.call_deferred()
	return field


# Small dialog for a folder project's hidden extensions: one line,
# e.g. ".uid .import".
func _ask_hidden_extensions(index : int) -> void:
	var project : Dictionary = document_manager.projects.projects[index]
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.title = "Hidden extensions in %s" % project.name
	dialog.ok_button_text = "Save"
	var line : LineEdit = LineEdit.new()
	line.text = " ".join(project.hidden_extensions)
	line.placeholder_text = ".uid .import"
	line.custom_minimum_size.x = 260
	dialog.add_child(line)
	var save : Callable = func(_text : String = "") -> void:
		dialog.hide()
		document_manager.set_project_option(index, "hidden_extensions", ProjectList.parse_extensions(line.text))
	line.text_submitted.connect(save)
	dialog.confirmed.connect(save)
	_show_dialog(dialog)
	line.grab_focus.call_deferred()


func _save_then(path : String, on_done : Callable) -> void:
	if document_manager.needs_save_path():
		_show_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, func(new_path : String):
			_replace_then(new_path, func() -> void:
				document_manager.save_as(new_path)
				on_done.call(new_path)
			)
		, OS.get_environment("HOME").path_join(path))
	else:
		_save_in_place(on_done.bind(path))


# Saves the shown file where it is. A file that isn't UTF-8 asks first
# (saving writes its � for good). `then` runs only once it's saved, so a
# cancelled or failed save keeps the tab and its edits.
func _save_in_place(then : Callable) -> void:
	var path : String = document_manager.active_path
	var save : Callable = func() -> void:
		document_manager.save_current()
		if not document_manager.is_dirty(path):
			then.call()
	var damaged : int = document_manager.damaged_count(path)
	if damaged == 0:
		save.call()
		return
	var dialog : ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "%s isn't UTF-8: saving replaces %d unreadable character%s with � for good.\nSave anyway?" % [path.get_file(), damaged, "" if damaged == 1 else "s"]
	dialog.ok_button_text = "Save anyway"
	dialog.confirmed.connect(save)
	_show_dialog(dialog)


func _show_dialog(dialog : AcceptDialog) -> void:
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered()


func _update_indent_button() -> void:
	sidebar.set_indent_icon(document_manager.uses_spaces())


# `start`: a file (its folder, its name filled in) or a folder ending in /
func _show_file_dialog(mode : FileDialog.FileMode, on_selected : Callable, start : String = "") -> void:
	var dialog : FileDialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	if not start.is_empty():
		dialog.current_path = start
	dialog.file_selected.connect(on_selected)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered_ratio()
