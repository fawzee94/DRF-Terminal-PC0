extends SceneTree

# godot --headless --path . --script res://standalone/outline_check.gd
# Outline: per-language members (GDScript, QML, Python, Markdown, shell,
# cfg), locals and comments skipped, A→Z keeps groups, row keys unique
# and free of line numbers, the fallback from the box parser's regions.

var failures : int = 0


func _initialize() -> void:
	_gdscript_groups()
	_locals_skipped()
	_comments_skipped()
	_qml_tree()
	_qml_brace_in_string()
	_python_tree()
	_markdown_levels()
	_shell_functions()
	_cfg_sections()
	_unknown_ext()
	_sorted_keeps_groups()
	_keys_unique()
	_sorted_ties_by_line()
	_generic_tree()
	_generic_brace_line()
	_generic_comments()
	_generic_tabs()
	_generic_nameless_brackets()
	_filtered_keeps_parents()
	_regions_on_top()
	_region_line_dropped()
	print("outline_check: %s" % ("ok" if failures == 0 else "%d FAILED" % failures))
	quit()


func _gdscript_groups() -> void:
	var items : Array[Outline.Item] = _build("extends Node\nfunc a():\n\tpass\nsignal hit\n@export var speed := 1\nconst MAX = 3\nclass Inner:\n\tvar x\n\tfunc b():\n\t\tpass", "gd")
	_expect(_names(items) == "hit:S speed:P MAX:P a:M Inner:C", "gdscript order: %s" % _names(items))
	if items.size() == 5:
		_expect(_names(items[4].children) == "x:P b:M", "gdscript inner class: %s" % _names(items[4].children))
		_expect(items[1].line == 4 and items[1].column == 12, "speed at (4, 12): (%d, %d)" % [items[1].line, items[1].column])


func _locals_skipped() -> void:
	var items : Array[Outline.Item] = _build("func f():\n\tvar local = 1\n\tfor i in 3:\n\t\tvar deep = 2", "gd")
	_expect(_names(items) == "f:M", "gdscript locals skipped: %s" % _names(items))
	items = _build("def f():\n    x = 1\nY = 2", "py")
	_expect(_names(items) == "Y:P f:M", "python locals skipped: %s" % _names(items))


func _comments_skipped() -> void:
	_expect(_build("# func old():\n#var x", "gd").is_empty(), "gdscript comment lines skipped")
	var items : Array[Outline.Item] = _build("Item {\n  // function f() {}\n  /* property int p: 1\n  signal s */\n}", "qml")
	_expect(items.size() == 1 and items[0].children.is_empty(), "qml comments skipped: %s" % _tree(items))
	items = _build("```\n# not\n```\n# Yes", "md")
	_expect(_names(items) == "Yes:C", "markdown fence skipped: %s" % _names(items))


func _qml_tree() -> void:
	var items : Array[Outline.Item] = _build("Window {\n  id: win\n  property int count: 0\n  signal done\n  function go() {}\n  onClosing: {}\n  anchors { fill: parent }\n  Rectangle {\n    id: card\n    readonly property color tint: \"red\"\n  }\n}", "qml")
	_expect(_names(items) == "Window  win:C", "qml root: %s" % _names(items))
	if items.size() == 1:
		_expect(_names(items[0].children) == "done:S count:P go:M onClosing:M Rectangle  card:C", "qml members: %s" % _names(items[0].children))
		var last : Array[Outline.Item] = items[0].children
		if not last.is_empty():
			_expect(_names(last.back().children) == "tint:P", "qml nested: %s" % _names(last.back().children))
	items = _build("Item {\n  Component.onCompleted: start()\n}", "qml")
	_expect(_tree(items) == "Item:C(Component.onCompleted:M)", "qml dotted handler: %s" % _tree(items))


func _qml_brace_in_string() -> void:
	var items : Array[Outline.Item] = _build("Item {\n  Text { text: \"}\" }\n  property int after: 1\n}", "qml")
	_expect(_tree(items) == "Item:C(after:P Text:C)", "qml brace in string: %s" % _tree(items))


func _python_tree() -> void:
	var items : Array[Outline.Item] = _build("class A:\n    n = 0\n    @staticmethod\n    def f(): pass\nasync def g(): pass", "py")
	_expect(_tree(items) == "g:M A:C(n:P f:M)", "python tree: %s" % _tree(items))
	_expect(_build("x == 1\nv: int = 2", "py").size() == 1, "python: == isn't an assignment, annotated one is")


func _markdown_levels() -> void:
	var items : Array[Outline.Item] = _build("# A\n## B\n### C\n## D\n# E", "md")
	_expect(_tree(items) == "A:C(B:C(C:C) D:C) E:C", "markdown levels: %s" % _tree(items))


func _shell_functions() -> void:
	var items : Array[Outline.Item] = _build("build() {\n}\nfunction clean {\n}\nup () {\n}\n# old() {", "sh")
	_expect(_names(items) == "build:M clean:M up:M", "shell functions: %s" % _names(items))


func _cfg_sections() -> void:
	var items : Array[Outline.Item] = _build("; top\n[a]\nk=1\n[b c]", "cfg")
	_expect(_names(items) == "a:C b c:C", "cfg sections: %s" % _names(items))


func _unknown_ext() -> void:
	_expect(_build("func a():", "txt").is_empty(), "unknown extension: nothing")
	_expect(Outline.language_for("bashrc") == "shell", "bashrc is shell")
	_expect(Outline.language_for("tscn") == "cfg", "tscn is cfg")
	_expect(Outline.language_for("") == "", "no extension: fallback")


func _sorted_keeps_groups() -> void:
	var items : Array[Outline.Item] = _build("func z():\n\tpass\nfunc a():\n\tpass\nsignal y", "gd")
	var sorted : Array[Outline.Item] = Outline.sorted(items)
	_expect(_names(sorted) == "y:S a:M z:M", "sorted: %s" % _names(sorted))
	_expect(_names(items) == "y:S z:M a:M", "input left alone: %s" % _names(items))


func _sorted_ties_by_line() -> void:
	var lines : PackedStringArray = []
	for i : int in 40:
		lines.append("# Same")
	var sorted : Array[Outline.Item] = Outline.sorted(Outline.build(lines, "md"))
	var in_order : bool = true
	for i : int in sorted.size():
		in_order = in_order and sorted[i].line == i
	_expect(in_order, "same names keep file order when sorted: %s" % [sorted.map(func(item : Outline.Item) -> int: return item.line)])


func _keys_unique() -> void:
	var text : String = "var x\nvar x\nclass P:\n\tfunc _init():\n\t\tpass\nclass Q:\n\tfunc _init():\n\t\tpass"
	var keys : Array = _keys(_build(text, "gd"))
	var unique : Dictionary = {}
	for key : String in keys:
		unique[key] = true
	_expect(keys.size() == 6 and unique.size() == 6, "keys unique: %s" % [keys])
	_expect(_keys(_build("\n" + text, "gd")) == keys, "a line above keeps every key")


# files with no patterns: nested by indent, read from the text alone, so
# folds and box settings can't change it
func _generic_tree() -> void:
	var items : Array[Outline.Item] = _build("a:\n\tb\n\t\tc\n\td\ne", "txt")
	_expect(_tree(items) == "a::C(b:C)", "generic tree: %s" % _tree(items))
	_expect(_build("plain words", "txt").is_empty(), "plain text: nothing")


func _generic_brace_line() -> void:
	var items : Array[Outline.Item] = _build("foo()\n{\n\tx\n}", "c")
	_expect(_names(items) == "foo():C" and items[0].line == 0, "brace on its own line: one row: %s" % _names(items))
	items = _build("pkgs:\n\n{\n\tx\n}", "nix")
	_expect(_names(items) == "pkgs::C", "lone bracket named after the line above: %s" % _names(items))
	items = _build("void f()\n// doc\n\n{\n    y;\n}", "c")
	_expect(_names(items) == "void f():C" and items[0].line == 0, "a comment between doesn't name the bracket: %s" % _names(items))


# a tab is as wide as the editor's indent: here 4, so "\tb" and "    c"
# sit at the same depth and b holds nothing
func _generic_tabs() -> void:
	var lines : PackedStringArray = "a\n\tb\n    c".split("\n")
	_expect(_tree(Outline.build(lines, "txt", 4)) == "a:C", "tab = 4 spaces: %s" % _tree(Outline.build(lines, "txt", 4)))
	_expect(_tree(Outline.build(lines, "txt", 2)) == "a:C(b:C)", "tab = 2 spaces: %s" % _tree(Outline.build(lines, "txt", 2)))
	var items : Array[Outline.Item] = Outline.build("x\n\t\ty".split("\n"), "txt", 4)
	_expect(items.size() == 1 and items[0].column == 0, "columns stay characters")


func _generic_comments() -> void:
	var items : Array[Outline.Item] = _build("// a\n\t// b\nreal\n\tx\n-- c\n\ty", "txt")
	_expect(_names(items) == "real:C", "generic comment lines skipped: %s" % _names(items))
	items = _build("/*\n * doc\n */\nreal\n\tx\n--\n\ty", "c")
	_expect(_names(items) == "real:C", "block comment lines and a bare -- skipped: %s" % _names(items))
	items = _build("f() {\n  *p = 1;\n}\ncmd\n  --flag", "c")
	_expect(_names(items) == "f() {:C cmd:C", "*p and --flag are code: %s" % _names(items))
	items = _build("* a\n  * b\n  * c\n* d", "txt")
	_expect(_tree(items) == "* a:C", "a bullet list outside /* */ is text: %s" % _tree(items))
	items = _build("/*\nfoo\n  bar\n*/\n/* one */\nreal\n\tx", "c")
	_expect(_names(items) == "real:C", "everything inside /* */ skipped: %s" % _names(items))


# a bracket with nothing to name it after gets no row; what's in it moves up
func _generic_nameless_brackets() -> void:
	var items : Array[Outline.Item] = _build("{\n  \"a\": {\n    \"b\": 1\n  }\n}", "json")
	_expect(_tree(items) == "\"a\": {:C", "JSON root bracket: no row: %s" % _tree(items))
	items = _build("[\n  {\n    \"x\": {\n      \"y\": 1\n    }\n  }\n]", "json")
	_expect(_tree(items) == "\"x\": {:C", "objects in an array: no rows of their own: %s" % _tree(items))
	# GNU style: the brace indented under its header, one row
	items = _build("int main()\n{\n  if (x)\n    {\n      if (y)\n        {\n          z ();\n        }\n    }\n}", "c")
	_expect(_tree(items) == "int main():C(if (x):C(if (y):C))", "GNU braces: one row each: %s" % _tree(items))


func _filtered_keeps_parents() -> void:
	var rows : Array[Dictionary] = Outline.rows(_build("class Inner:\n\tvar speed\n\tfunc b():\n\t\tpass\nfunc spin():\n\tpass", "gd"))
	_expect(_shown_names(rows, "SP") == "spin Inner speed", "filter shows matches and the rows above them: %s" % _shown_names(rows, "SP"))
	_expect(_shown_names(rows, "inner") == "Inner speed b", "a match shows everything under it: %s" % _shown_names(rows, "inner"))
	_expect(_shown_names(rows, "zz") == "", "no match: nothing")
	_expect(_shown_names(rows, "") == "spin Inner speed b", "empty filter: all")


# marks as the editor gives them: 0 opens Setup, 1 opens a nameless one,
# 3 closes it, 4 closes Setup, 6 opens Tail (never closed)
func _regions_on_top() -> void:
	var lines : PackedStringArray = "#+ Setup\n#+\nfunc a():\n#-\n#-\nvar x\n#+  Tail ".split("\n")
	var marks : Dictionary[int, bool] = {0: true, 1: true, 3: false, 4: false, 6: true}
	var items : Array[Outline.Item] = Outline.with_regions(Outline.build(lines, "gd"), lines, marks)
	_expect(_tree(items) == "Setup:R(Region:R) Tail:R x:P a:M", "regions on top, nested: %s" % _tree(items))
	_expect(items[0].column == 3 and items[1].column == 4, "region column at its name: %d %d" % [items[0].column, items[1].column])
	var sorted : Array[Outline.Item] = Outline.sorted(items)
	_expect(_names(sorted) == "Setup:R Tail:R x:P a:M", "A→Z keeps regions first: %s" % _names(sorted))


# the fallback reads `--+ Setup` (Lua) as code: without the drop it'd
# also be a section holding x, y
func _region_line_dropped() -> void:
	var lines : PackedStringArray = "--+ Setup\n  x:\n    y\n--+ Other".split("\n")
	var plain : Array[Outline.Item] = Outline.build(lines, "lua")
	_expect(_tree(plain) == "--+ Setup:C(x::C)", "setup: the fallback makes a row of it: %s" % _tree(plain))
	var items : Array[Outline.Item] = Outline.with_regions(plain, lines, {0: true, 3: true})
	_expect(_tree(items) == "Setup:R(Other:R) x::C", "region line not also a section, its rows move up: %s" % _tree(items))


# helpers

func _build(text : String, extension : String) -> Array[Outline.Item]:
	return Outline.build(text.split("\n"), extension)


# "name:K name:K", K = first letter of the kind
func _names(items : Array[Outline.Item]) -> String:
	var parts : PackedStringArray = []
	for item : Outline.Item in items:
		parts.append("%s:%s" % [item.name, "RSPMC"[item.kind]])
	return " ".join(parts)


# names with children in brackets
func _tree(items : Array[Outline.Item]) -> String:
	var parts : PackedStringArray = []
	for item : Outline.Item in items:
		var part : String = "%s:%s" % [item.name, "RSPMC"[item.kind]]
		if not item.children.is_empty():
			part += "(%s)" % _tree(item.children)
		parts.append(part)
	return " ".join(parts)


# the names of the rows the filter shows, in order
func _shown_names(rows : Array[Dictionary], text : String) -> String:
	var shown : Dictionary[String, bool] = Outline.shown_keys(rows, text)
	var names : PackedStringArray = []
	for row : Dictionary in rows:
		if shown.has(row.key):
			names.append(row.item.name)
	return " ".join(names)


func _keys(items : Array[Outline.Item]) -> Array:
	return Outline.rows(items).map(func(row : Dictionary) -> String: return row.key)


func _expect(ok : bool, message : String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", message)
