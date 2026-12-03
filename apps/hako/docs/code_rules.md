# Code rules

textblocks-specific rules only. The general coding rules live in the
root `~/Claude/CLAUDE.md`.

## File layout order

Every script follows this section order (already the pattern in
`addons/bocks`, keep it consistent):

1. `@tool` / `class_name` / `extends`
2. signals
3. enums
4. constants
5. static variables
6. `@export` variables
7. regular variables
8. `@onready` variables
9. static methods
10. overridden built-in virtuals (`_init`, `_enter_tree`, `_ready`, `_process`, `_physics_process`)
11. signal handling (`connect_signals()` / `disconnect_signals()`)
12. signal firing (the `_on_*` handlers)
13. regular methods
14. private methods (leading underscore)
15. inner classes

## Inheritance: strategy objects only

The root checklist allows inheritance for interchangeable behaviours
behind one interface; in this project that is the **only** case it's
used. Example: `RegionKind` objects owned by `RegionParser`, one per way
of detecting a region (indent/fold, comment, pragma, brace). The owner
still **has-a** list of them, it doesn't subclass them in.

## Styling (standalone)

Style through `standalone/theme.tres`, never per node. No
`theme_override_*` in scenes except layout spacing (container
`separation`, `MarginContainer` margins). No `add_theme_*_override` or
color constants in scripts. A node that needs a different look gets a
type variation in the theme (e.g. `DimLabel`) and sets
`theme_type_variation`. Exception: a colour that comes from the user's
own data, not the theme, may be set in code (`SyntaxPanel` draws each
keyword box in its group's colour as a preview). Same for a font from
the user's data (`LanguageDelimiters` sets a language's own font).
Exception: a style that animates (it has no single theme value
mid-way) may be a code-made copy of the theme's, overridden on the node
only while it animates; whoever ends the animation removes the override
(`Sidebar._morph_corners`: the sidebar's corners round / square during
the collapse slide and the outline shrink).
Exception: a fade a stylebox can't draw (a gradient) is drawn in code,
its colours read from the theme (`EdgeFade`; `SideFade`: the sidebar
boxes' edge facing the code fades into the `Panel` background, drawn on
the box's `draw` signal so it sits under the box's children). A strip
drawn over a side-faded box follows it (`EdgeFade.follow_side_fade`). A node asked for its own
class's or variation's style returns its override, so read the
theme's value from `ThemeDB.get_project_theme()`. Scripts that need a color read it from the theme
(`ThemeDB.get_project_theme()`, or `get_theme_color` on a Control).

Theme type fallback goes through base classes: a `Button` style also
lands on `CheckBox`, `OptionButton` etc. unless they set their own.

`Theme.has_font()` is true whenever the theme has a `default_font`. To
ask whether a type has its own font, check `get_font_list(type)`.

To size a Button by its text (e.g. a capped width), measure
`get_combined_minimum_size()` after it's in the tree (our theme's font)
and before turning on `clip_text` / `text_overrun_behavior` (both drop
the text width from the minimum). See `ProjectBar._rebuild()`.

A LineEdit's minimum size uses the larger of its `normal` and
`read_only` styles, even when it isn't read-only. A LineEdit variation
that changes padding must set `read_only` too (see `ProjectNameEdit`).

Fonts never search system fonts (`allow_system_fallback=false`) and are
drawn from a distance field (`multichannel_signed_distance_field=true`:
text stays sharp when a button scales, `PointerFeel`). A new font gets
both in its `.import` file (`FontChoice` sets them in code) and ends its fallback chain at
DepartureMono (which ends at Unifont, Unifont Upper).

A SpinBox's text ignores `SpinBoxInnerLineEdit` / `SpinBox` sizes in our
theme (Godot's built-in value wins). Give its `get_line_edit()` the
`SmallSpinBoxLineEdit` variation instead.

## Animation standards

One animation per kind of change, so the app moves the same way
everywhere. A new feature picks its kind here; a new kind is agreed
with the human partner and added to this list.

| Kind | Animation | Where |
|---|---|---|
| Content changes (one thing replaced by another) | `ViewSwap`: fade out drifting 12px back, fade in from 12px ahead, 0.12 s + 0.18 s; forward unless going back | sidebar views, Settings pages, file header, documents |
| Buttons | `PointerFeel` squish on press, size-based (~8px narrower, at least 85 %); not checkboxes / toggles | every `BaseButton` through `PointerFeel.watch` |
| Hover | `PointerFeel` lift: a lighter shade (115 %) and ~4px bigger (at most 105 %), 0.1 s in / 0.15 s out; buttons keep their background / outline hover underneath; clickable text only lifts (`attach_text`); list rows (`ItemList`) keep their row tint (exception: a row can't lift; tree rows are `AnimatedTree` buttons and do). Never a pointing-hand cursor | every `BaseButton` (checkboxes too), the file name |
| A section opening / closing | `Reveal` slide: height grows / shrinks while it fades, 0.45 s | info panel, Syntax languages, `AnimatedTree` folders and rows added / removed |
| Pointing out one item (after a jump) | highlight: `modulate` to a 160 % shade, held until the next click (or leaving), back over 0.3 s ease-out | a Settings search result's row (`SettingsView._end_highlight`) |
| A floating strip appearing / leaving | fade: `modulate.a` 0 ↔ 1, 0.15 s; hidden once faded out | info strip beside the collapsed toolbar and its Ln / Col / Sel (`InfoStrip._fade_control`) |
| Folders in a tree | `AnimatedTree`: a `Reveal` slide (see above); rows added / removed slide too | Open files, folder projects, the Open view |
| Sidebar collapse / expand | slide: the editor's edge glides, the panel fades, 0.5 s | `editor.gd` |
| App start | the whole app fades in after the splash, 0.6 s | `editor.gd` |

## Settings view

Anything with text inside Settings uses `text_overrun_behavior`
ellipsis. The view sits
in a `ScrollContainer` with horizontal scroll off, so any fixed text
width becomes the sidebar's minimum width.

`ScrollContainer`'s `scrollbar_v_separation` has no effect here; the
gap to the scrollbar is the `ScrollbarGap` `MarginContainer` around
`Categories` (the pages, the list and the search results).

A new page is a child of `Categories` with a `Pinnable` child: that's
what puts it in the list (glyph + label) and makes it pinnable. A new
tool goes in `ToolsBox` only: its Tools page row is built from it. A new
setting or tool gets a `Pinnable` child too (`id`, `glyph`, `label`);
on a button it writes "glyph label" into the text (`icon_only`: the
glyph, the label as tooltip), so don't type the glyph into the scene.
Single region-kind ticks are not pinnable (they're per extension).

A new CodeEdit option the user can change = one entry in
`GeneralSettings.DEFAULTS`, one line in `GeneralSettings.apply()`, a row
in `GeneralPanel`. Fixed CodeEdit setup stays in
`DocumentManager._build_code_edit()`.

## Theme values

A new editable theme value = one entry in `ThemeValues.VALUES` plus its
default in `_read_defaults()`. Matching is by the value in `theme.tres`,
so give a new themed item the same value as the named one it should
follow (e.g. the accent RGB). Never write `theme.tres` from the app.

Write theme items through `ThemeValues._apply()`, which keeps the
theme quiet and leaves one `theme.emit_changed()` to the caller: every
stylebox / font write on a live theme otherwise refreshes every
control.

## Opening files

Add a CodeEdit to the tree before setting its text (see
`DocumentManager.open_file()`): text set outside the tree is shaped in
Godot's default font, then all over again in the theme font.

## CodeEdit search

`set_search_text` / `set_search_flags` don't redraw: call
`queue_redraw()` after. `search()` with `SEARCH_BACKWARDS` misses
matches, so `FindReplace` finds the previous match by walking forward.
Run `godot --headless --path . --script
res://standalone/find_replace_check.gd` after touching `FindReplace`.

A `LineEdit` stops editing on Enter. Set
`keep_editing_on_text_submit` when Enter shouldn't end typing (find
view fields). `TextEdit.text_changed` fires deferred, at the end of the
frame.

## Input actions

Add actions through `ProjectSettings` in the editor. Set the event's
`device = -1` (all devices), a fresh `InputEventKey` saved from a
script gets a device id that never matches the keyboard.

## Editing scenes and the theme

Never edit an open `.tscn` or `theme.tres` as text: the Godot editor
saves its own copy over it on Play. Go through the editor (Godot MCP
Native scene tools / `execute_editor_script` + `ResourceSaver.save`), or
close the tab first.

When moving nodes in a scene from an editor script, don't set `owner`
on everything under them: `find_children(..., owned = false)` includes
Godot's internal nodes (dialog / popup internals) and setting their
owner bakes them into the `.tscn`. `reparent()` keeps owners already.


A `Label` defaults to `size_flags_vertical` shrink-center, so in an
HBox it gets centered by its box, not its glyphs. To line up labels of
different sizes, top-align them (`size_flags_vertical = 0`) and offset
by measured glyph bounds (see `CurrentFileLabel`).

Documents' CodeEdits live in `EditorArea`, a container: never anchor
them or other often-hidden controls to fill a plain `Control`. Anchors
resize hidden nodes too (a hidden CodeEdit re-wraps all its lines);
containers skip hidden children.

A new scrolling panel gets the edge fade with one line,
`EdgeFade.attach(scroller)` (Tree, ItemList, ScrollContainer or
TextEdit/CodeEdit).

A new settings row joins the `SettingsView.ROW_GROUP` group (one node
holding the label and its control), so the settings filter finds it.

A new input action the user can rebind = one entry in
`KeybindSettings.ACTIONS` (action name → label) plus its default keys
in `project.godot`.
