class_name Outline
extends RefCounted

# A file's members as a tree (regions, signals, properties, methods,
# containers like classes, QML objects, headings, sections), read line by
# line with a few patterns per language. Other files: nested by
# indentation. Regions come from the editor's region tags. Pure:
# same lines in, same items out, nothing handed in edited.

# enums
# also the order inside each level
enum Kind { REGION, SIGNAL, PROPERTY, METHOD, CONTAINER }

# constants
const LANGUAGES : Dictionary[String, String] = {
	"gd": "gdscript",
	"qml": "qml",
	"py": "python",
	"md": "markdown",
	"markdown": "markdown",
	"sh": "shell",
	"bash": "shell",
	"bashrc": "shell",
	"cfg": "cfg",
	"ini": "cfg",
	"godot": "cfg",
	"tscn": "cfg",
	"tres": "cfg",
	}

# any @annotations (with arguments) and `static` before a GDScript keyword
const GD_PREFIX : String = "^(?:@\\w+(?:\\([^)]*\\))?\\s+)*(?:static\\s+)?"

# static variables
static var _compiled : Dictionary[String, RegEx] = {}


# static methods

# "" = no patterns for it: nested by indentation
static func language_for(extension : String) -> String:
	return LANGUAGES.get(extension, "")


# tab_size: how many spaces a tab counts as when nesting by indentation
# (files with no patterns); the editor's own indent size
static func build(lines : PackedStringArray, extension : String, tab_size : int = 4) -> Array[Item]:
	match language_for(extension):
		"gdscript":
			return _grouped(_indented(lines, _gdscript_rules(), ["#"]))
		"python":
			return _grouped(_indented(lines, _python_rules(), ["#"]))
		"qml":
			return _grouped(_qml(lines))
		"markdown":
			return _markdown(lines)
		"shell":
			return _flat(lines, _shell_rules(), ["#"])
		"cfg":
			return _flat(lines, [[_rx("^\\[(?<name>[^\\]]+)\\]"), Kind.CONTAINER]], ["#", ";"])
	return _generic(lines, tab_size)


# region rows on top of `items`. `marks`: line → true where a region
# opens, false where one closes (the editor's own region check). A row
# the language found on a region line (the fallback reads Lua's
# `--+ Setup` as code) is dropped, its children move up.
static func with_regions(items : Array[Item], lines : PackedStringArray, marks : Dictionary[int, bool]) -> Array[Item]:
	var top : Array[Item] = []
	# the lists rows go in: the top, then each open region's children
	var open : Array = [top]
	var at : Array[int] = marks.keys()
	at.sort()
	for line : int in at:
		if marks[line]:
			var item : Item = _region_item(lines[line], line)
			open.back().append(item)
			open.append(item.children)
		elif open.size() > 1:
			open.pop_back()
	top.append_array(_without_lines(items, marks))
	return top


# A→Z inside each kind, at every level; new items, the input is left alone
static func sorted(items : Array[Item]) -> Array[Item]:
	var result : Array[Item] = []
	for item : Item in items:
		result.append(item.with_children(sorted(item.children)))
	result.sort_custom(func(a : Item, b : Item) -> bool:
		if a.kind != b.kind:
			return a.kind < b.kind
		var order : int = a.name.naturalnocasecmp_to(b.name)
		# same name: file order (sort_custom alone doesn't keep it)
		return order < 0 if order != 0 else a.line < b.line)
	return result


# the rows a filter shows: those whose name holds `text` (any case),
# everything under them and the rows above them; "" shows all
static func shown_keys(rows : Array[Dictionary], text : String) -> Dictionary[String, bool]:
	var parents : Dictionary[String, String] = {}
	var matched : Dictionary[String, bool] = {}
	# rows come parents first, so a match's children see it
	for row : Dictionary in rows:
		parents[row.key] = row.parent
		if text.is_empty() or matched.has(row.parent) or row.item.name.findn(text) != -1:
			matched[row.key] = true
	var shown : Dictionary[String, bool] = {}
	for key : String in matched:
		var at : String = key
		while not at.is_empty() and not shown.has(at):
			shown[at] = true
			at = parents[at]
	return shown


# flat, in display order: {key, parent, item}. A key is built from names,
# never line numbers, so a row keeps its key while lines move.
static func rows(items : Array[Item], parent : String = "") -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	var seen : Dictionary[String, int] = {}
	for item : Item in items:
		var key : String = "%s/%d:%s" % [parent, item.kind, item.name]
		seen[key] = seen.get(key, 0) + 1
		if seen[key] > 1:
			key += "#%d" % seen[key]
		result.append({"key": key, "parent": parent, "item": item})
		result.append_array(rows(item.children, key))
	return result


# GDScript / Python: a member counts only at its container's body indent,
# so a local `var` inside a function body is skipped
static func _indented(lines : PackedStringArray, rules : Array, comments : Array[String]) -> Array[Item]:
	var top : Array[Item] = []
	# open containers: their indent, their body's indent (-1 = not seen yet), their children
	var open : Array[Dictionary] = [{"indent": -1, "body": 0, "items": top}]
	for line : int in lines.size():
		var text : String = lines[line]
		var code : String = text.strip_edges(true, false)
		if code.strip_edges().is_empty() or _starts_with_any(code, comments):
			continue
		var indent : int = text.length() - code.length()
		while open.size() > 1 and indent <= open.back().indent:
			open.pop_back()
		var frame : Dictionary = open.back()
		if frame.body == -1:
			frame.body = indent
		if indent != frame.body:
			continue
		var item : Item = _match(code, rules, line, indent)
		if item:
			frame.items.append(item)
			if item.kind == Kind.CONTAINER:
				open.append({"indent": indent, "body": -1, "items": item.children})
	return top


# QML: objects nest by braces; braces in strings and comments don't count
static func _qml(lines : PackedStringArray) -> Array[Item]:
	var rules : Array = _qml_rules()
	var top : Array[Item] = []
	# open objects: the depth their members sit at, their item, its children
	var open : Array[Dictionary] = [{"depth": 0, "item": null, "items": top}]
	var depth : int = 0
	var in_comment : bool = false
	for line : int in lines.size():
		var text : String = lines[line]
		var code : String = text.strip_edges(true, false)
		var starts_in_comment : bool = in_comment
		var depth_before : int = depth
		var scanned : Vector2i = _scan_braces(text, in_comment)
		depth = maxi(0, depth + scanned.x)
		in_comment = scanned.y == 1
		while open.size() > 1 and open.back().depth > depth_before:
			open.pop_back()
		var frame : Dictionary = open.back()
		if starts_in_comment or depth_before != frame.depth or code.begins_with("//") or code.begins_with("/*"):
			continue
		var id : RegExMatch = _rx("^id\\s*:\\s*(?<name>\\w+)").search(code)
		if id and frame.item:
			frame.item.name += "  " + id.get_string("name")
			continue
		var item : Item = _match(code, rules, line, text.length() - code.length())
		if item:
			frame.items.append(item)
			if item.kind == Kind.CONTAINER:
				open.append({"depth": depth_before + 1, "item": item, "items": item.children})
	return top


# headings nest by level; lines inside ``` / ~~~ fences don't count
static func _markdown(lines : PackedStringArray) -> Array[Item]:
	var heading : RegEx = _rx("^ {0,3}(?<marks>#{1,6})\\s+(?<name>.+?)(?:\\s+#+)?\\s*$")
	var top : Array[Item] = []
	# [heading level, the list its children go in]
	var open : Array = [[0, top]]
	var in_fence : bool = false
	for line : int in lines.size():
		var code : String = lines[line].strip_edges()
		if code.begins_with("```") or code.begins_with("~~~"):
			in_fence = not in_fence
			continue
		var found : RegExMatch = null if in_fence else heading.search(lines[line])
		if not found:
			continue
		var level : int = found.get_string("marks").length()
		while open.back()[0] >= level:
			open.pop_back()
		var item : Item = Item.new(found.get_string("name"), Kind.CONTAINER, line, found.get_start("name"))
		open.back()[1].append(item)
		open.append([level, item.children])
	return top


# any other file: a line with more-indented lines under it is a
# container holding the containers among them
static func _generic(lines : PackedStringArray, tab_size : int) -> Array[Item]:
	var code : Array[int] = []
	var in_block : bool = false
	for line : int in lines.size():
		var text : String = lines[line].strip_edges()
		if not in_block and not text.is_empty() and not _is_generic_comment(text):
			code.append(line)
		# a /* … */ block: skipped up to the line that closes it
		if in_block:
			in_block = not text.contains("*/")
		elif text.begins_with("/*"):
			in_block = text.find("*/", 2) == -1
	var top : Array[Item] = []
	# [indent, the list its children go in]
	var open : Array = [[-1, top]]
	# how deep each code line sits, tabs counted as tab_size spaces
	var depths : Array[int] = []
	for line : int in code:
		depths.append(_indent_width(lines[line], tab_size))
	for at : int in code.size():
		var indent : int = depths[at]
		if at + 1 == code.size() or depths[at + 1] <= indent:
			continue
		while open.back()[0] >= indent:
			open.pop_back()
		var named : int = _named_line(lines, code, depths, at)
		if not _has_word(lines[named]):
			# nothing to name it after (JSON's outer `{`): what's in it moves up
			open.append([indent, open.back()[1]])
			continue
		var item : Item = Item.new(lines[named].strip_edges(), Kind.CONTAINER, named, _indent_of(lines[named]))
		open.back()[1].append(item)
		open.append([indent, item.children])
	return top


# every matching line, no nesting (shell functions, cfg sections)
static func _flat(lines : PackedStringArray, rules : Array, comments : Array[String]) -> Array[Item]:
	var result : Array[Item] = []
	for line : int in lines.size():
		var code : String = lines[line].strip_edges(true, false)
		if _starts_with_any(code, comments):
			continue
		var item : Item = _match(code, rules, line, lines[line].length() - code.length())
		if item:
			result.append(item)
	return result


static func _gdscript_rules() -> Array:
	return [
		[_rx(GD_PREFIX + "signal\\s+(?<name>\\w+)"), Kind.SIGNAL],
		[_rx(GD_PREFIX + "(?:var|const|enum)\\s+(?<name>\\w+)"), Kind.PROPERTY],
		[_rx(GD_PREFIX + "func\\s+(?<name>\\w+)"), Kind.METHOD],
		[_rx("^class\\s+(?<name>\\w+)"), Kind.CONTAINER],
		]


static func _python_rules() -> Array:
	return [
		[_rx("^class\\s+(?<name>\\w+)"), Kind.CONTAINER],
		[_rx("^(?:async\\s+)?def\\s+(?<name>\\w+)"), Kind.METHOD],
		# `name =` or `name: type =`, not `==`
		[_rx("^(?<name>[A-Za-z_]\\w*)\\s*(?::[^=]+)?=(?!=)"), Kind.PROPERTY],
		]


static func _qml_rules() -> Array:
	return [
		# `Type {` / `Behavior on x {`: an uppercase type opens an object
		[_rx("^(?<name>[A-Z][\\w.]*)\\s*(?:on\\s+[\\w.]+\\s*)?\\{"), Kind.CONTAINER],
		[_rx("^signal\\s+(?<name>\\w+)"), Kind.SIGNAL],
		[_rx("^(?:(?:default|readonly|required)\\s+)*property\\s+[\\w.<>]+\\s+(?<name>\\w+)"), Kind.PROPERTY],
		[_rx("^function\\s+(?<name>\\w+)"), Kind.METHOD],
		# handlers: `onClicked:`, `Component.onCompleted:`
		[_rx("^(?<name>(?:\\w+\\.)*on[A-Z]\\w*)\\s*:"), Kind.METHOD],
		]


static func _shell_rules() -> Array:
	return [
		[_rx("^function\\s+(?<name>[\\w.:-]+)"), Kind.METHOD],
		[_rx("^(?<name>[\\w.:-]+)\\s*\\(\\s*\\)"), Kind.METHOD],
		]


# the first rule whose pattern matches the line, as an item
static func _match(code : String, rules : Array, line : int, indent : int) -> Item:
	for rule : Array in rules:
		var found : RegExMatch = rule[0].search(code)
		if found:
			return Item.new(found.get_string("name"), rule[1], line, indent + found.get_start("name"))
	return null


# items of each level in kind order (signals first), file order inside a kind
static func _grouped(items : Array[Item]) -> Array[Item]:
	var result : Array[Item] = []
	for kind : int in Kind.values():
		for item : Item in items:
			if item.kind == kind:
				result.append(item.with_children(_grouped(item.children)))
	return result


# a region's row: named by what follows its marker and tag (`#+ Setup`,
# Godot glues the two), "Region" when nothing does
static func _region_item(text : String, line : int) -> Item:
	var found : RegExMatch = _rx("^\\s*\\S+\\s*(?<name>.*?)\\s*$").search(text)
	var name : String = found.get_string("name")
	return Item.new(name if not name.is_empty() else "Region", Kind.REGION, line, found.get_start("name"))


# items with the rows on `lines` taken out, their children moved up
static func _without_lines(items : Array[Item], lines : Dictionary[int, bool]) -> Array[Item]:
	var result : Array[Item] = []
	for item : Item in items:
		var children : Array[Item] = _without_lines(item.children, lines)
		if lines.has(item.line):
			result.append_array(children)
		else:
			result.append(item.with_children(children))
	return result


# x: how much the brace depth changed; y: 1 when the line ends inside /* */.
# Braces in "…" / '…' strings and comments don't count.
static func _scan_braces(text : String, in_comment : bool) -> Vector2i:
	var change : int = 0
	var quote : String = ""
	var at : int = 0
	while at < text.length():
		var ch : String = text[at]
		var pair : String = text.substr(at, 2)
		if in_comment:
			if pair == "*/":
				in_comment = false
				at += 1
		elif not quote.is_empty():
			if ch == "\\":
				at += 1
			elif ch == quote:
				quote = ""
		elif pair == "//":
			break
		elif pair == "/*":
			in_comment = true
			at += 1
		elif ch == "\"" or ch == "'":
			quote = ch
		elif ch == "{":
			change += 1
		elif ch == "}":
			change -= 1
		at += 1
	return Vector2i(change, 1 if in_comment else 0)


# comment lines in files with no patterns (inside /* */ is handled by
# _generic); `--` only on its own (`-- note`), so `--flag` stays code
static func _is_generic_comment(text : String) -> bool:
	return _starts_with_any(text, ["#", "//", "/*", ";"]) or _rx("^--(?:\\s|$)").search(text) != null


# code[at]'s line, or for one with no letters or digits (`{`, `[`) the
# code line before it (comments and blank lines skipped) when that one
# has some and sits at the same depth (`foo()` over its `{`)
static func _named_line(lines : PackedStringArray, code : Array[int], depths : Array[int], at : int) -> int:
	var line : int = code[at]
	if _has_word(lines[line]) or at == 0:
		return line
	var before : int = code[at - 1]
	return before if _has_word(lines[before]) and depths[at - 1] == depths[at] else line


static func _has_word(text : String) -> bool:
	return _rx("[\\p{L}\\p{N}]").search(text) != null


static func _starts_with_any(code : String, prefixes : Array[String]) -> bool:
	for prefix : String in prefixes:
		if code.begins_with(prefix):
			return true
	return false


# the indent's width in spaces, a tab counting tab_size
static func _indent_width(text : String, tab_size : int) -> int:
	var width : int = 0
	for ch : String in text:
		if ch == "\t":
			width += tab_size
		elif ch == " ":
			width += 1
		else:
			break
	return width


static func _indent_of(text : String) -> int:
	return text.length() - text.strip_edges(true, false).length()


# patterns are compiled once and kept
static func _rx(pattern : String) -> RegEx:
	if not _compiled.has(pattern):
		_compiled[pattern] = RegEx.create_from_string(pattern)
	return _compiled[pattern]


# inner classes

class Item:
	var name : String
	var kind : Kind
	var line : int
	# where the name starts on its line
	var column : int
	var children : Array[Item] = []

	func _init(name_ : String, kind_ : Kind, line_ : int, column_ : int) -> void:
		name = name_
		kind = kind_
		line = line_
		column = column_

	# a copy holding other children
	func with_children(new_children : Array[Item]) -> Item:
		var copy : Item = Item.new(name, kind, line, column)
		copy.children = new_children
		return copy
