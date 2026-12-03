extends SceneTree

# godot --headless --path . --script res://standalone/syntax_no_extension_check.gd
# A lone "." in a language's extensions = files with no extension
# (Untitled ones too); other files keep their own language. The panel's
# field keeps the "." (a leading dot is only trimmed off a real
# extension). Sets the blocks in memory, never saves syntax.cfg.

var failures : int = 0


func _initialize() -> void:
	var settings : SyntaxSettings = SyntaxSettings.new()
	var plain : Dictionary = SyntaxSettings.defaults()[0].merged({"extensions": ["."], "line_comment": "%"}, true)
	var text : Dictionary = SyntaxSettings.defaults()[0].merged({"extensions": ["txt"], "line_comment": ";"}, true)
	settings._blocks = [text, plain]
	_expect(settings.block_for("/home/Documents/test2").get("line_comment") == "%", "test2: the . language")
	_expect(settings.block_for("Untitled-3").get("line_comment") == "%", "Untitled-3: the . language")
	_expect(settings.block_for("/home/notes.txt").get("line_comment") == ";", "notes.txt: txt")
	_expect(settings.block_for("Untitled-3.txt").get("line_comment") == ";", "Untitled-3.txt: txt")
	_expect(settings.block_for("/home/a.md").is_empty(), "a.md: none")

	var panel : SyntaxPanel = SyntaxPanel.new()
	root.add_child(panel)
	panel.settings = settings
	panel._blocks = [text.duplicate(true)]
	# _commit saves: stop at the parsing, the save is the panel's own
	var parsed : Array = panel._parse_extensions(". , .sh, bashrc")
	_expect(parsed == [".", "sh", "bashrc"], "field keeps ., trims .sh: %s" % [parsed])
	print("FAILURES: %d" % failures)
	quit()


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL ") + message)
