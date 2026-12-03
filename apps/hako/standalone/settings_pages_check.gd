extends SceneTree

# godot --headless --path . --script res://standalone/settings_pages_check.gd
# Settings opens on a list of pages; a click fades through to the page
# (header title follows), ← / Esc go back, Esc on the list closes.
# Reopening keeps the last page. The tools row (icons, names as tooltips,
# pinnable) shows with the list only. A pinned page opens Settings on it, again
# closes it. The search lists matching settings from every page (and the
# tools); a result opens its page scrolled to it, lit until the next click
# (or leaving the page); a tool runs.

const SWAP_SECONDS : float = ViewSwap.OUT_SECONDS + ViewSwap.IN_SECONDS + 0.05

var failures : int = 0


func _initialize() -> void:
	var sidebar : Sidebar = load("res://standalone/sidebar.tscn").instantiate()
	root.add_child(sidebar)
	# short enough that General scrolls
	sidebar.size = Vector2(314, 500)
	await process_frame
	sidebar.set_region_kind_settings(RegionKindSettings.new())
	var view : SettingsView = sidebar.settings_view
	var pages : Array[Control] = view.all_pages()
	var list : Control = view._list
	var buttons : Array = list.get_children()

	_expect(pages.size() == buttons.size() + 1 and buttons.size() >= 5, "one row per page, Tools aside: %d pages, %d rows" % [pages.size(), buttons.size()])
	_expect(buttons.all(func(button : Node) -> bool: return button is Button and button.theme_type_variation == &"SettingsPageButton"), "rows are plain page buttons")
	_expect(pages.all(func(page : Control) -> bool: return not page.visible), "pages start hidden")

	sidebar.settings_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	_expect(list.is_visible_in_tree() and view.page() == null, "Settings opens on the list")

	# the tools row: icons with tooltips, at the bottom, pinnable
	var tools : Array = view.tools.get_child(1).get_children()
	_expect(tools.size() == 7 and view.tools.is_visible_in_tree(), "seven tools shown with the list: %d" % tools.size())
	_expect(tools.all(func(tool : Button) -> bool: return tool.text == Pinnable.of(tool).glyph and tool.tooltip_text == Pinnable.of(tool).label), "tools are icons, names in tooltips")
	_expect(view.tools.get_index() > view.scroll.get_index(), "tools sit below the list")
	# the row wraps: more tools never widen the sidebar (its minimum is 200px)
	_expect(view.tools.get_combined_minimum_size().x < 200.0, "the tools row wraps: needs %.0f px" % view.tools.get_combined_minimum_size().x)
	_expect(view.tools_page in pages and Pinnable.of(view.tools_page).id == "tools", "Tools is a page, pinnable")
	var menus : Array = []
	Pinnable.of(tools[0]).menu_requested.connect(func(at : Vector2) -> void: menus.append(at))
	var right_click : InputEventMouseButton = InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	tools[0].gui_input.emit(right_click)
	_expect(menus.size() == 1, "right click on a tool: the pin menu")
	sidebar.pin_bar.pin_menu.hide()

	# a row fades through to its page, the title follows
	var page : Control = pages[1]
	buttons[1].pressed.emit()
	_expect(view._swap.is_playing(), "a row fades through")
	await create_timer(SWAP_SECONDS).timeout
	_expect(page.visible and not list.visible and view.page() == page, "the page replaced the list")
	_expect(not view.tools.visible, "tools hide on a page")
	_expect(sidebar.view_title.text == view.page_title() and view.page_title().ends_with(Pinnable.of(page).label), "header shows the page: '%s'" % sidebar.view_title.text)

	# ← goes back to the list, title back to Settings
	sidebar.back_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	_expect(list.visible and not page.visible and sidebar._shown_view == view, "← on a page: back to the list")
	_expect(view.tools.visible, "tools back with the list")
	_expect(sidebar.view_title.text.ends_with("Settings"), "title back to Settings: '%s'" % sidebar.view_title.text)
	_expect(not view.back(), "back() on the list does nothing")

	# Esc: page → list → closed
	buttons[0].pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	view._input(_cancel())
	await create_timer(SWAP_SECONDS).timeout
	_expect(list.visible and sidebar._shown_view == view, "Esc on a page: back to the list")
	view._input(_cancel())
	await create_timer(SWAP_SECONDS).timeout
	_expect(sidebar._shown_view == sidebar.documents_view, "Esc on the list closes Settings")

	# reopens on the last page
	buttons[0].pressed.emit()
	sidebar.settings_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	buttons[2].pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	sidebar.settings_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	sidebar.settings_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	_expect(pages[2].visible and view.page() == pages[2] and sidebar.view_title.text == view.page_title(), "reopens on the last page")
	sidebar.settings_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout

	# a pinned page: opens Settings on it, again closes
	Pinnable.of(pages[3]).activate()
	await create_timer(SWAP_SECONDS).timeout
	_expect(sidebar._shown_view == view and view.page() == pages[3] and pages[3].visible, "a pin opens its page")
	_expect(sidebar.view_title.text == view.page_title(), "pin: header shows the page")
	Pinnable.of(pages[3]).activate()
	await create_timer(SWAP_SECONDS).timeout
	_expect(sidebar._shown_view == sidebar.documents_view, "the pin again closes Settings")
	# while another page is open, a pin swaps to its page
	sidebar.settings_button.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	Pinnable.of(pages[0]).activate()
	await create_timer(SWAP_SECONDS).timeout
	_expect(sidebar._shown_view == view and view.page() == pages[0] and pages[0].visible and not pages[3].visible, "a pin swaps pages while open")

	# the Tools heading: a page button over the icons, opening a row per tool
	var heading : Button = view.tools.get_child(0)
	_expect(not Pinnable.of(view.tools_page).glyph.is_empty(), "the Tools page has its glyph")
	_expect(heading.theme_type_variation == &"SettingsPageButton" and heading.text == "%s  Tools" % Pinnable.of(view.tools_page).glyph, "the heading is a page row with its glyph: '%s'" % heading.text)
	heading.pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	var tool_rows : Array = view.tools_page.get_children().filter(func(node : Node) -> bool: return node is Button)
	_expect(view.page() == view.tools_page and view.tools_page.visible and not view.tools.visible, "the heading opens the Tools page")
	_expect(tool_rows.size() == tools.size() and tools.all(func(tool : Button) -> bool: return tool_rows.any(func(row : Button) -> bool: return row.text == "%s  %s" % [Pinnable.of(tool).glyph, Pinnable.of(tool).label])), "a full row per tool: %s" % [tool_rows.map(func(row : Button) -> String: return row.text)])
	_expect(sidebar.view_title.text.ends_with("Tools"), "header: '%s'" % sidebar.view_title.text)
	var indents : Array = []
	sidebar.auto_indent_requested.connect(func() -> void: indents.append(true))
	tool_rows.filter(func(row : Button) -> bool: return row.text.ends_with("Auto-indent"))[0].pressed.emit()
	_expect(indents.size() == 1, "a row runs its tool")
	var row_menus : Array = []
	var indent_pin : Pinnable = sidebar.indent_style_button.get_node("Pinnable")
	indent_pin.menu_requested.connect(func(at : Vector2) -> void: row_menus.append(at))
	var indent_row : Button = tool_rows.filter(func(row : Button) -> bool: return row.text.ends_with(indent_pin.label))[0]
	indent_row.gui_input.emit(right_click)
	_expect(row_menus.size() == 1, "right click on a row: the same tool's pin menu")
	sidebar.pin_bar.pin_menu.hide()
	sidebar.set_indent_icon(true)
	_expect(indent_row.text.begins_with(Sidebar.SPACES_GLYPH), "the row follows the tool's glyph")
	view.back()
	await create_timer(SWAP_SECONDS).timeout

	# search: one flat list across pages and tools, instead of the list
	view.back()
	await create_timer(SWAP_SECONDS).timeout
	var entries : Array[Dictionary] = [{"text": "Minimap width", "page_name": "General"}, {"text": "Accent", "page_name": "Theme"}]
	_expect(SettingsFilter.matches("mini", entries).size() == 1 and SettingsFilter.matches("theme", entries).size() == 1 and SettingsFilter.matches("zzz", entries).is_empty(), "matches(): text or page name, any case")
	_search(view, "indent")
	var results : Control = view.filter.results
	_expect(results.visible and not list.visible and not view.tools.visible, "typing swaps the list for the results at once")
	var size_result : Control = _result(results, "Indent size")
	_expect(size_result != null and size_result.get_child(1).text == "General", "a setting shows with its page: %s" % [_texts(results)])
	_expect(_result(results, "Auto-indent", "Tools") != null and _result(results, "Auto-indent", "Keybinds") != null, "tools are in the results, beside the same name elsewhere")
	_search(view, "keybinds")
	_expect(results.get_child_count() > 1 and results.get_child(0).get_child_count() == 1 and results.get_child(0).get_child(0).text.ends_with("Keybinds"), "a page name: the page first, then its settings")

	# Esc clears: back where it was (the list here, a page below)
	view._input(_cancel())
	_expect(list.visible and not results.visible and view.tools.visible and view.filter.text.is_empty(), "Esc clears the search, list back")
	_expect(sidebar._shown_view == view, "that Esc doesn't close")
	buttons[1].pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	_search(view, "e")
	view._input(_cancel())
	_expect(pages[1].visible and not results.visible and view.page() == pages[1], "Esc on a search from a page: the page back")

	# a setting: its page fades in, scrolled to it, the row lit up
	_search(view, "Line guide column")
	_result(results, "Line guide column").get_child(0).pressed.emit()
	await create_timer(ViewSwap.OUT_SECONDS + 0.05).timeout
	var general : Control = pages[0]
	var row : Control = view.filter._rows(general).filter(func(each : Control) -> bool: return view.filter._name_of(each) == "Line guide column")[0]
	_expect(general.visible and view.page() == general and view.filter.text.is_empty() and not results.visible, "a result opens its page, search cleared")
	_expect(row.modulate.r > 1.0, "the setting lights up: %.2f" % row.modulate.r)
	var top : float = row.global_position.y - view.scroll.global_position.y
	_expect(view.scroll.scroll_vertical > 0 and top >= -1.0 and top < view.scroll.size.y, "scrolled to the setting: %.0f px down" % top)
	await create_timer(1.0).timeout
	_expect(is_equal_approx(row.modulate.r, SettingsView.HIGHLIGHT_SHADE), "still lit a second later: %.2f" % row.modulate.r)
	view._input(_click())
	await create_timer(SettingsView.HIGHLIGHT_FADE_SECONDS + 0.05).timeout
	_expect(row.modulate == Color.WHITE, "a click fades it back")
	# leaving the page ends it too
	_search(view, "Line guide column")
	_result(results, "Line guide column").get_child(0).pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	_expect(row.modulate.r > 1.0, "lit again from a second search")
	view.back()
	await create_timer(SWAP_SECONDS).timeout
	_expect(row.modulate == Color.WHITE, "leaving the page fades it back")
	buttons[0].pressed.emit()
	await create_timer(SWAP_SECONDS).timeout
	_expect(sidebar.view_title.text == view.page_title(), "header shows the page")

	# a tool runs, the search clears, the page stays
	var ran : Array = []
	sidebar.auto_indent_requested.connect(func() -> void: ran.append(true))
	_search(view, "auto-indent")
	_result(results, "Auto-indent", "Tools").get_child(0).pressed.emit()
	_expect(ran.size() == 1 and view.filter.text.is_empty() and general.visible and not results.visible, "a tool result runs it, the page back")

	print("FAILURES: %d" % failures)
	quit()


func _search(view : SettingsView, query : String) -> void:
	view.filter.text = query
	view.filter.text_changed.emit(query)


# the result line whose button reads `name` (on that page, if given)
func _result(results : Control, name : String, page_name : String = "") -> Control:
	for line : Control in results.get_children():
		if line.get_child(0).text == name and (page_name.is_empty() or line.get_child(1).text == page_name):
			return line
	return null


func _texts(results : Control) -> Array:
	return results.get_children().map(func(line : Control) -> String: return line.get_child(0).text)


func _click() -> InputEventMouseButton:
	var event : InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func _cancel() -> InputEventAction:
	var event : InputEventAction = InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	return event


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
