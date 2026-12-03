class_name SettingsFilter
extends LineEdit

# Searches every setting on every page, and the tools: typing fills
# `results` with one row per match, its page dimmed beside it. A page
# whose name matches comes first, then all its settings.

# signals
# typing started (true) or the field was cleared (false)
signal search_changed(active : bool)
# a result was clicked; page null: a tool, row null: the page itself
signal chosen(row : Control, page : Control)

# exported variables
@export var results : VBoxContainer

# regular variables
# handed in by SettingsView
var pages : Array[Control] = []
var tools : Control

# static methods

# entries whose text or page name holds the query (any case)
static func matches(query : String, entries : Array[Dictionary]) -> Array[Dictionary]:
	var found : Array[Dictionary] = []
	found.assign(entries.filter(func(entry : Dictionary) -> bool: return entry.text.containsn(query) or entry.page_name.containsn(query)))
	return found


# overridden built-in virtual methods:

func _ready() -> void:
	text_changed.connect(_on_text_changed)
	visibility_changed.connect(func(): if not is_visible_in_tree(): reset())


# signal firing

# the old results go even when clearing: hidden anyway, rebuilt on typing
func _on_text_changed(query : String) -> void:
	for child : Node in results.get_children():
		results.remove_child(child)
		child.queue_free()
	if query.is_empty():
		search_changed.emit(false)
		return
	for entry : Dictionary in matches(query, _entries()):
		results.add_child(_make_result(entry))
	search_changed.emit(true)


# regular methods

# clear() sends no text_changed: the results stay up for a fade-out
func reset() -> void:
	clear()
	search_changed.emit(false)


# private methods

func _entries() -> Array[Dictionary]:
	var entries : Array[Dictionary] = []
	for page : Control in pages:
		var page_name : String = Pinnable.of(page).label
		entries.append(_entry(null, page, page_name, "%s  %s" % [Pinnable.of(page).glyph, page_name]))
		for row : Control in _rows(page):
			entries.append(_entry(row, page, page_name, _name_of(row)))
	for row : Control in _rows(tools):
		entries.append(_entry(row, null, "Tools", _name_of(row)))
	return entries


func _entry(row : Control, page : Control, page_name : String, name : String) -> Dictionary:
	var text : String = name + " " + _text_of(row) if row else name
	return {"row": row, "page": page, "page_name": page_name, "name": name, "text": text}


func _make_result(entry : Dictionary) -> HBoxContainer:
	var line : HBoxContainer = HBoxContainer.new()
	var button : Button = Button.new()
	button.text = entry.name
	button.theme_type_variation = &"SettingsPageButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: chosen.emit(entry.row, entry.page))
	line.add_child(button)
	# the page itself needs no page label
	if entry.row:
		var page_label : Label = Label.new()
		page_label.text = entry.page_name
		page_label.theme_type_variation = &"DimLabel"
		line.add_child(page_label)
	return line


func _rows(container : Control) -> Array[Control]:
	var found : Array[Control] = []
	found.assign(get_tree().get_nodes_in_group(SettingsView.ROW_GROUP).filter(func(node): return container.is_ancestor_of(node)))
	return found


# a pin's label, else a button's text, else the row's first label
func _name_of(row : Control) -> String:
	var pinnable : Pinnable = Pinnable.of(row)
	if pinnable:
		return pinnable.label
	if row is Button:
		return row.text
	for label : Label in row.find_children("*", "Label", true, false):
		if not label.text.is_empty():
			return label.text
	return ""


func _text_of(node : Node) -> String:
	var text : String = node.text if node is Label or node is Button else ""
	for child : Node in node.get_children():
		text += " " + _text_of(child)
	return text
