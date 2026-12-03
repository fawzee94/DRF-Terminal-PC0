# Outline pane — design

## Why

Long files are hard to get into. The human partner wants to see at a
glance what a file offers (its signals, properties, methods, objects)
and click one to jump there, like other IDEs' outline / symbol views.
Mainly GDScript and QML today, but any structured file a couple of pages
long.

## Goals

- A pane under the documents tree listing the active document's members
  as a tree. Click a row → the editor jumps to that line.
- Built-in patterns for: **GDScript** (`gd`), **QML** (`qml`), **Python**
  (`py`), **Markdown** (`md`), **shell** (`sh`, `bash`, `bashrc`),
  **cfg / ini** (`cfg`, `ini`, `godot`, `tscn`, `tres`).
- Any other file: a generic fallback built from the box parser's blocks.
- Order: file order by default, an A→Z toggle (remembered).
- A draggable divider between the documents tree and the outline,
  remembered.

## Non-goals (v1)

- Languages beyond the six above. C / C++ / Java / C# aren't patterned
  (no keyword before a function); they get the fallback.
- User-editable outline patterns. They're built into the code, separate
  from the Syntax settings (my call: writing regexes in settings is a
  chore, and none of the six needs it).
- A filter box in the pane (my call: left out of v1, see Open items).
- Highlighting the row the caret is in as you move (follow caret). Open
  items.
- The Godot editor plugin (`addons/bocks`). Standalone only.
- External tools (universal-ctags). Researched and dropped: a separate
  program to install, no QML, too slow to run after every typing pause.

## Anti-goals

- Lag while typing in long files.
- Rows flickering / sliding around on every keystroke.
- Wrong rows that send you to the wrong line (a miss is better than a
  false hit).

## What it looks like

Sidebar Documents view, top to bottom: header, toolbar, project bar,
then a **vertical split**:

- top: the open-files tree / folder panel, Unsaved list, filter bar
  (what's there today);
- bottom: the **outline pane**: a small header row (glyph + "Outline",
  then an A→Z toggle button on the right), then the tree.

The split's offset is saved in `user://layout.cfg` (`[outline]`
section), the same way `SplitMemory` saves the sidebar split. Other
sidebar views (Open, Settings, Find) hide the whole Documents view,
outline included, as today.

Each row: a kind glyph (Nerd glyph, written as `\uXXXX`), then the name.
No group header rows (my call: in a QML tree every object would get its
own headers, too noisy); the groups show through their order and glyph.

Empty states (dim label in place of the tree): Untitled with no text,
or a file with nothing found → "Nothing to outline".

The tree is an `AnimatedTree`, so folding a class / object animates like
the file tree. Everything starts open (my call).

## What goes in it

One tree shape for every language. The file is the root (not shown);
containers (inner class, QML object, heading, section) nest their
members. **Inside each level the order is: signals → properties →
methods → nested containers**, each group in file order. A→Z sorts
inside each group and keeps the groups and the nesting.

Per language (my calls on the details, the human partner chose the
languages and the GDScript order):

| Language | Nesting by | Signals | Properties | Methods | Containers |
|---|---|---|---|---|---|
| GDScript | indent | `signal x` | `var`, `const`, `enum`, any annotations before them (`@export var`, `@onready var`) | `func`, `static func` | `class X` |
| QML | braces | `signal x` | `property`, `readonly` / `required` / `default property` | `function x`, handlers `onX:` | `Type {` objects, label `Type  id` when an `id:` line sits directly inside |
| Python | indent | — | top-level and class-level `NAME =` / `name: type =` | `def`, `async def` | `class X` |
| Markdown | heading level | — | — | — | `#` … `######` headings (each nests deeper ones) |
| shell | — (flat) | — | — | `name() {`, `function name` | — |
| cfg / ini | — (flat) | — | — | — | `[section]` (keys not listed: `.tscn` / `project.godot` would run to hundreds of rows) |

The row's label is the name only (no parameters, no types).

Lines inside comments are skipped. Strings: QML brace counting ignores
braces inside `"…"` / `'…'` and after `//`. A `def` / `func` inside a
Python triple-quoted string may show as a false row:
`# ponytail: line-by-line, no multi-line string state; track it like the parser if it shows up`.

**Fallback** (any other extension, or a file with no extension): the
box parser's regions for the active document
(`BocksAttachment.editor_parser[code_edit].finalized_regions`), comment
regions dropped. Each region → a row labelled with its header line's
text (trimmed), nested like the regions. It depends on which box kinds
are on for that extension; that's acceptable for a fallback (my call).

## Behaviour

- **Click a row** → caret to that line, column at the start of the name;
  unfold whatever fold hides that line; `center_viewport_to_caret()`;
  the editor gets focus. Same moves as `GoToLinePopup._on_text_submitted`.
- **Updates**: the outline rebuilds when the active document's parser
  emits `regions_updated` (already 80 ms after typing pauses, only while
  shown) and when the active document changes. One trigger for both
  per-language and fallback.
- **Stable rows**: `AnimatedTree` keys rows by a path string. The key is
  built from the names (parent key + `/` + kind + name, `#2` etc. for a
  duplicate name at the same level), **not the line number**, so typing
  above a member doesn't remove and re-add every row. On rebuild, rows
  whose key is gone are removed, new ones added, existing ones keep
  their row and get their line / label updated. A whole new document
  replaces the tree without animation.
- **A→Z**: toggle button in the pane header; state saved in
  `user://layout.cfg` `[outline] sorted`.

## Structure (builder's guide)

- **`Outline`** (static, pure): `build(lines, extension) -> items`.
  Same input, same output; touches nothing else. One rule table per
  language (patterns per kind + nesting style). Self-check script
  `outline_check.gd` with a sample file per language.
- **Fallback**: a pure function from a region list to the same items.
- **Item**: name, kind, line, column, children. Plain data.
- **`OutlinePane`** (scene + script): header, A→Z toggle, `AnimatedTree`,
  empty label. Handed the active `CodeEdit` and its parser
  (`set_document(code_edit, parser, extension)`); emits nothing upward
  for jumps, it moves the caret on the `CodeEdit` it was handed.
- **Sidebar**: wraps the existing tree + Unsaved + filter and the pane
  in a `VSplitContainer`; the editor passes the active document down
  where it already calls `set_active_editor`.
- Scene edits go through the Godot editor (see `code_rules.md`, "Editing
  scenes and the theme"); styling through `theme.tres` variations.

## Left to the builder

- Exact regexes, glyph choices, label font sizes / variations.
- Whether the fallback lives in `Outline` or next to it.
- Rebuild cost: measure at 5000 lines; the target is no visible hitch
  while typing (the parse is ~36 ms there already).
