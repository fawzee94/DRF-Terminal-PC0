extends SceneTree

# godot --headless --path . --script res://standalone/project_bar_check.gd
# A plain project switch keeps the buttons (only the highlight moves), so
# the clicked one squishes; clicking the active one keeps it highlighted;
# a changed list of names rebuilds.

var failures : int = 0


func _initialize() -> void:
	var bar : ProjectBar = ProjectBar.new()
	bar.size = Vector2(400, 40)
	root.add_child(bar)
	var projects : Array = [{"name": "ONE"}, {"name": "TWO"}]
	bar.project_selected.connect(func(index : int) -> void: bar.show_projects(projects, index))
	bar.show_projects(projects, 0)
	await process_frame
	# what the editor does; root has no tree yet in _initialize
	PointerFeel.watch(root)
	await process_frame
	var buttons : Array = bar.get_children()

	_click(bar.get_child(1))
	await process_frame
	_expect(bar.get_children() == buttons, "switch keeps the buttons")
	_expect(buttons[1].button_pressed and not buttons[0].button_pressed, "highlight moved")
	_expect(buttons[1].scale.x < 1.0, "clicked one squishes: %.3f" % buttons[1].scale.x)
	await create_timer(PointerFeel.PRESS_SECONDS + 0.1).timeout

	_click(buttons[1])
	await process_frame
	_expect(buttons[1].button_pressed and not buttons[0].button_pressed, "clicking the active one keeps it highlighted")

	bar.show_projects([{"name": "ONE"}, {"name": "RENAMED"}], 1)
	await process_frame
	_expect(bar.get_child(1) != buttons[1] and bar.get_child(1).text == "RENAMED" and bar.get_child(1).button_pressed, "new names rebuild")

	# right-click menu: folder projects get the ticks and the extensions entry
	var options : Array = []
	bar.project_option_changed.connect(func(index : int, key : String, value : Variant) -> void: options.append([index, key, value]))
	bar.hidden_extensions_requested.connect(func(index : int) -> void: options.append([index, "extensions"]))
	var folder : Dictionary = {"name": "GAME", "root": "/tmp/game", "show_hidden": false, "hide_extensions": true, "hidden_extensions": []}
	bar.show_projects([{"name": "ONE"}, folder], 1)
	await process_frame
	var folder_button : Button = bar.get_child(1)
	_expect(folder_button.theme_type_variation == &"ProjectButton" and folder_button.text == TreeRow.FOLDER_GLYPH + " GAME" and folder_button.tooltip_text == "/tmp/game", "folder project: same style, folder glyph, root as tooltip")
	_expect(bar.get_child(0).theme_type_variation == &"ProjectButton" and bar.get_child(0).text == "ONE", "ordinary project unchanged")
	bar._fill_menu(0)
	_expect(bar._menu.item_count == 2, "ordinary project: Rename, Close")
	bar._fill_menu(1)
	var show_at : int = bar._menu.get_item_index(ProjectBar.SHOW_HIDDEN_ID)
	var hide_at : int = bar._menu.get_item_index(ProjectBar.HIDE_EXTENSIONS_ID)
	_expect(show_at != -1 and not bar._menu.is_item_checked(show_at) and bar._menu.is_item_checked(hide_at) and bar._menu.get_item_index(ProjectBar.EXTENSIONS_ID) != -1, "folder project: ticks as in its data")
	bar._on_menu_id_pressed(ProjectBar.SHOW_HIDDEN_ID)
	bar._on_menu_id_pressed(ProjectBar.HIDE_EXTENSIONS_ID)
	bar._on_menu_id_pressed(ProjectBar.EXTENSIONS_ID)
	_expect(options == [[1, "show_hidden", true], [1, "hide_extensions", false], [1, "extensions"]], "ticks flip, extensions asked %s" % [options])

	print("FAILURES: %d" % failures)
	quit()


func _click(button : Button) -> void:
	var at : Vector2 = button.get_global_rect().get_center()
	for pressed : bool in [true, false]:
		var event : InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
