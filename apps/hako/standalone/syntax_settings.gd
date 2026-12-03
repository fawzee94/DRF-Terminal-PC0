class_name SyntaxSettings
extends RefCounted

# Per-language highlighting, edited in Settings > Syntax.
# An ordered list of blocks; each block is a dictionary:
# {"extensions": ["gd"], "font": "", "line_comment": "#", "block_comment_start": "",
#  "block_comment_end": "", "comment_color": Color, "double_quotes": true,
#  "single_quotes": true, "string_color": Color,
#  "numbers": true, "number_color": Color, "symbols": true,
#  "symbol_color": Color, "functions": true, "function_color": Color,
#  "members": true, "member_color": Color,
#  "groups": [{"name": "Keywords", "keywords": ["if", ...], "color": Color}]}
# The first block listing an extension wins it.

# constants
const SETTINGS_PATH : String = "user://syntax.cfg"
const SECTION : String = "syntax"
const KEY : String = "blocks"
# in a language's extensions: files with no extension (Untitled ones too)
const NO_EXTENSION : String = "."
const GD_KEYWORDS : Array[String] = [
	"if", "elif", "else", "for", "while", "break", "continue", "pass",
	"return", "match", "func", "class", "class_name", "extends", "var",
	"const", "static", "enum", "signal", "await", "yield", "self",
	"true", "false", "null", "and", "or", "not", "in", "is", "as", "void",
	"super", "preload",
	]
const C_LIKE_KEYWORDS : Array[String] = [
	"if", "else", "for", "while", "do", "break", "continue", "return",
	"switch", "case", "default", "function", "var", "let", "const",
	"class", "extends", "new", "this", "true", "false", "null",
	"undefined", "typeof", "instanceof", "import", "export", "from",
	"void", "int", "float", "double", "char", "bool", "struct",
	"public", "private", "protected", "static", "include", "namespace",
	]

# regular variables
var _blocks : Array = []

# static methods

static func defaults() -> Array:
	return [
		_block(["gd"], "#", "", "", true, true, [_group("Keywords", GD_KEYWORDS)]),
		_block(["json", "nix"], "#", "", "", true, false, [_group("Literals", ["true", "false", "null"])]),
		_block(["js", "ts", "c", "cpp", "h", "hpp", "qml"], "//", "/*", "*/", true, true, [_group("Keywords", C_LIKE_KEYWORDS)]),
		]


# Index of the first block listing the extension, -1 if none.
static func owner_in(blocks : Array, extension : String) -> int:
	for index : int in blocks.size():
		if extension in blocks[index].extensions:
			return index
	return -1


# Extensions of blocks[index] that an earlier block already owns:
# {extension: owner index}.
static func clashes_in(blocks : Array, index : int) -> Dictionary:
	var found : Dictionary = {}
	for extension : String in blocks[index].extensions:
		var owner : int = owner_in(blocks, extension)
		if owner != index:
			found[extension] = owner
	return found


# Keywords of block.groups[group] that an earlier group already has:
# {keyword: owner group index}. The first group wins a keyword.
static func keyword_clashes_in(block : Dictionary, group : int) -> Dictionary:
	var found : Dictionary = {}
	for keyword : String in block.groups[group].keywords:
		for earlier : int in group:
			if keyword in block.groups[earlier].keywords:
				found[keyword] = earlier
				break
	return found


# Keywords Godot's CodeHighlighter can never match: it splits lines into
# words (letters, digits, _), so "@export" is "@" plus the word "export".
static func unmatchable_keywords(keywords : Array) -> Array:
	return keywords.filter(func(keyword : String): return not keyword.is_valid_identifier())


# regular methods

func load() -> void:
	var config : ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	_blocks = _filled(config.get_value(SECTION, KEY, defaults()))


func blocks() -> Array:
	return _blocks.duplicate(true)


func set_blocks(new_blocks : Array) -> void:
	_blocks = _filled(new_blocks)
	var config : ConfigFile = ConfigFile.new()
	config.set_value(SECTION, KEY, _blocks)
	config.save(SETTINGS_PATH)


func reset() -> void:
	_blocks = defaults()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


# The block for a file's extension (NO_EXTENSION when it has none), or an
# empty dictionary.
func block_for(path : String) -> Dictionary:
	var extension : String = path.get_extension()
	var index : int = owner_in(_blocks, extension if not extension.is_empty() else NO_EXTENSION)
	return _blocks[index].duplicate(true) if index != -1 else {}


# private methods

static func _block(extensions : Array, line_comment : String, block_start : String, block_end : String, double_quotes : bool, single_quotes : bool, groups : Array) -> Dictionary:
	return {
		"extensions": extensions,
		# "" = the Theme code font.
		"font": "",
		"line_comment": line_comment,
		"block_comment_start": block_start,
		"block_comment_end": block_end,
		"comment_color": _theme_color("comment"),
		"double_quotes": double_quotes,
		"single_quotes": single_quotes,
		"string_color": _theme_color("string"),
		"numbers": true,
		"number_color": _theme_color("number"),
		"symbols": true,
		"symbol_color": _theme_color("symbol"),
		"functions": true,
		"function_color": _theme_color("function"),
		"members": true,
		"member_color": _theme_color("member"),
		"groups": groups,
		}


# Copies of the blocks with any missing key set to its default, e.g. a
# syntax.cfg saved before "numbers" existed.
static func _filled(blocks : Array) -> Array:
	var template : Dictionary = _block([], "", "", "", true, true, [])
	# merged() without overwrite only adds the keys a block lacks.
	return blocks.map(func(block : Dictionary) -> Dictionary: return block.duplicate(true).merged(template))


static func _group(group_name : String, keywords : Array) -> Dictionary:
	return {"name": group_name, "keywords": keywords.duplicate(), "color": _theme_color("keyword")}


static func _theme_color(item : String) -> Color:
	return ThemeDB.get_project_theme().get_color(item, "Syntax")
