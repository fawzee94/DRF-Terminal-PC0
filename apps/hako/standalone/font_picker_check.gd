extends SceneTree

# godot --headless --path . --script res://standalone/font_picker_check.gd
# FontPicker lists Default, Browse… and the installed fonts, shows the
# current choice, and emits a pick.

var failures : int = 0


func _initialize() -> void:
	var picker : FontPicker = FontPicker.new()
	root.add_child(picker)
	var chosen : Array = []
	picker.font_chosen.connect(func(choice): chosen.append(choice))

	_expect(picker.get_item_text(0) == "Default" and picker.get_item_text(1) == "Browse…", "first items %s, %s" % [picker.get_item_text(0), picker.get_item_text(1)])
	_expect(picker.selected == 0, "Default not selected at start")
	var families : Array[String] = FontChoice.system_fonts()
	_expect(picker.item_count == 3 + families.size(), "%d items for %d fonts" % [picker.item_count, families.size()])

	picker.choice = "/fonts/My Font.ttf"
	_expect(picker.get_item_text(picker.selected) == "My Font.ttf", "file shows as %s" % picker.get_item_text(picker.selected))

	if not families.is_empty():
		var last : int = picker.item_count - 1
		picker.select(last)
		picker.item_selected.emit(last)
		_expect(chosen == [families.back()] and picker.choice == families.back(), "picked %s" % [chosen])

	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
