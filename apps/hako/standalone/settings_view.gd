class_name SettingsView
extends VBoxContainer

# A list of pages (glyph + name) over the tools row; clicking a page swaps
# to it, ← or Esc swaps back. The page shown is kept while Settings is
# closed. Typing in the filter shows its results instead (at once); a
# result opens its page at that setting and lights it up until the next
# click.

# signals
signal cancelled
# the page shown changed: the header title follows
signal title_changed

# constants
const ROW_GROUP : StringName = &"setting_row"
# a result's setting lights up this much, until the next click
const HIGHLIGHT_SHADE : float = 1.6
const HIGHLIGHT_FADE_SECONDS : float = 0.3

# exported variables
# fades with the page, like it fades with a view
@export var header : Control
# the tools row: shown with the list only
@export var tools : Control
# its heading opens this page, one row per tool, built from the icons
@export var tools_page : Control

# regular variables
@onready var filter : SettingsFilter = $SettingsFilter
@onready var scroll : ScrollContainer = $SettingsScroll
@onready var pages_box : Control = $SettingsScroll/ScrollbarGap/Categories
var _list : VBoxContainer
# null: the list is shown
var _page : Control
# the search results are up, over the list / page
var _searching : bool = false
# the setting a result jumped to, lit until the next click
var _highlighted : Control
var _swap : ViewSwap = ViewSwap.new()

# overridden built-in virtual methods:

# the list is built from the pages: one button per page's Pinnable
func _ready() -> void:
	_list = VBoxContainer.new()
	pages_box.add_child(_list)
	pages_box.move_child(_list, 0)
	filter.pages = all_pages()
	filter.tools = tools
	filter.search_changed.connect(_on_search_changed)
	filter.chosen.connect(_on_result_chosen)
	visibility_changed.connect(func() -> void: if not is_visible_in_tree(): _end_highlight())
	for page : Control in all_pages():
		page.visible = false
		if page != tools_page:
			_list.add_child(_make_page_button(page))
	# the Tools page's button is the tools row's heading
	tools.add_child(_make_page_button(tools_page))
	tools.move_child(tools.get_child(-1), 0)
	for pinnable : Pinnable in _tool_pinnables():
		tools_page.add_child(_make_tool_row(pinnable))


func _input(event : InputEvent) -> void:
	# any click ends the highlight; the click still goes where it was aimed
	if event is InputEventMouseButton and event.pressed:
		_end_highlight()
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not filter.text.is_empty():
			filter.reset()
		elif not back():
			cancelled.emit()


# signal firing

# typing swaps the results in at once, clearing swaps them out
func _on_search_changed(active : bool) -> void:
	if active == _searching:
		return
	_end_highlight()
	_swap.finish()
	_set_shown(false)
	_searching = active
	_set_shown(true)


# a tool runs from where it is; a setting opens its page there
func _on_result_chosen(row : Control, page : Control) -> void:
	if not page:
		filter.reset()
		Pinnable.of(row).activate()
		return
	open_page(page, row)


# regular methods

# null opens the list; fades through while on screen, at once otherwise.
# row: scrolled to and lit up once the page is shown
func open_page(page : Control, row : Control = null) -> void:
	if page == _page and not _searching:
		return
	_end_highlight()
	var old : Array[Control] = _shown()
	_page = page
	if _searching:
		# reset() sends search_changed(false): already handled here
		_searching = false
		filter.reset()
	if is_visible_in_tree():
		_swap.play(self, _with_header(old), _with_header(_shown()), page != null, _on_page_shown.bind(row))
	else:
		_swap.finish()
		for control : Control in old:
			control.visible = false
		_set_shown(true)
		_on_page_shown(row)


# false when already on the list
func back() -> bool:
	if not _page:
		return false
	open_page(null)
	return true


func page() -> Control:
	return _page


func page_title() -> String:
	var pinnable : Pinnable = Pinnable.of(_page)
	return "%s  %s" % [pinnable.glyph, pinnable.label]


func all_pages() -> Array[Control]:
	var found : Array[Control] = []
	found.assign(pages_box.get_children().filter(func(node : Node) -> bool: return Pinnable.of(node) != null))
	return found


# private methods

func _on_page_shown(row : Control = null) -> void:
	scroll.scroll_vertical = 0
	title_changed.emit()
	if not row:
		return
	# the page's layout lands next frame: positions are known after it
	await get_tree().process_frame
	scroll.scroll_vertical = int(row.global_position.y - pages_box.global_position.y)
	_highlighted = row
	row.modulate = Color(HIGHLIGHT_SHADE, HIGHLIGHT_SHADE, HIGHLIGHT_SHADE, row.modulate.a)


func _end_highlight() -> void:
	if not is_instance_valid(_highlighted):
		return
	var tween : Tween = _highlighted.create_tween()
	tween.tween_property(_highlighted, "modulate", Color(1.0, 1.0, 1.0, _highlighted.modulate.a), HIGHLIGHT_FADE_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_highlighted = null


func _set_shown(shown : bool) -> void:
	for control : Control in _shown():
		control.visible = shown


func _shown() -> Array[Control]:
	if _searching:
		return [filter.results]
	if _page:
		return [_page]
	return [_list, tools]


# `+` would give an untyped Array, ViewSwap wants Array[Control]
func _with_header(controls : Array[Control]) -> Array[Control]:
	var all : Array[Control] = [header]
	all.append_array(controls)
	return all


# a tool's full row on the Tools page: runs and pins the same tool as its icon
func _make_tool_row(pinnable : Pinnable) -> Button:
	var button : Button = Button.new()
	button.theme_type_variation = &"SettingsPageButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var show_text : Callable = func() -> void: button.text = "%s  %s" % [pinnable.glyph, pinnable.label]
	show_text.call()
	# tabs / spaces swaps its glyph
	pinnable.glyph_changed.connect(show_text)
	button.pressed.connect(pinnable.activate)
	pinnable.listen_to(button)
	return button


func _tool_pinnables() -> Array[Pinnable]:
	var found : Array[Pinnable] = []
	found.assign(tools.find_children("*", "", true, false).filter(func(node : Node) -> bool: return node is Pinnable))
	return found


func _make_page_button(page : Control) -> Button:
	var pinnable : Pinnable = Pinnable.of(page)
	var button : Button = Button.new()
	button.text = "%s  %s" % [pinnable.glyph, pinnable.label]
	button.theme_type_variation = &"SettingsPageButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(open_page.bind(page))
	# right click on the row: the page's pin menu
	pinnable.listen_to(button)
	return button

