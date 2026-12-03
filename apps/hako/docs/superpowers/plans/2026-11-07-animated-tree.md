# AnimatedTree Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A tree made of real Controls whose folders open / close like `Reveal` (rows below slide), rows lift / squish like buttons. Piece 1 of the folder-projects design; nothing in the app uses it yet.

**Architecture:** `AnimatedTree` is a `ScrollContainer` holding a `VBoxContainer`. Every item is a block: `Reveal` → `VBoxContainer` [`TreeRow`, children `Reveal` → `VBoxContainer`]. The outer `Reveal` animates adding / removing the item, the inner one opening / closing a folder. Items are keyed by a path string the owner chooses. `TreeRow` is a flat `Button` (so `PointerFeel.watch` hooks it and the theme styles it) with an `HBoxContainer` inside: indent spacer, arrow, name label, open-icon label.

**Tech Stack:** Godot 4 GDScript, `standalone/theme.tres`, existing `Reveal`, `PointerFeel`, `EdgeFade`.

**Spec:** `docs/superpowers/specs/2026-11-07-folder-projects-design.md` (section 1)

## Global Constraints

- Open / close: `Reveal` itself, 0.45 s ease-out (was 0.3 s; changed after the click-test), reversible mid-way (`Reveal.SECONDS`).
- Rows answer the pointer like buttons: lift on hover, squish on press (`PointerFeel`).
- Style through `theme.tres` only: no `add_theme_*_override`, no colour constants in scripts (`docs/code_rules.md`). Row looks are theme type variations.
- Script section order from `docs/code_rules.md` (signals, constants, …, private methods).
- Teaching comments only on complex lines (GDScript rule).
- Checks are headless scripts: `extends SceneTree`, `_initialize()`, `await process_frame` after adding nodes, no `assert`, print `FAILURES: n`. After adding a `class_name`, run `godot --headless --path . --import` once.
- Run a check: `timeout 60 godot --headless --path . --script res://standalone/animated_tree_check.gd </dev/null 2>&1 | tail -30`; pass = `FAILURES: 0` and no `SCRIPT ERROR`.
- Compact folders (`a/b/c` on one row) are the owner's job: it adds one row with that label, keyed by the deepest folder's path.
- Not in piece 1: columns, inline editing, a lifted row while dragging, rename (the owner removes + adds; the live checker sees renames that way anyway).

## Review Focus

- Clicking a folder twice fast (double-click): must end in the state of the last toggle, not flicker or emit `rows_activated` for a folder. → test in Task 2.
- Removing a row that's selected or inside a closing folder: selection drops it, no errors from freed nodes mid-tween. → test in Task 1 / Task 2.
- `add_row` under a folder that's closed: added without animation, shown when the folder opens. → test in Task 1.
- Keyboard down past the last visible row / into a closed folder: skips hidden rows, stops at the end. → test in Task 2.
- `reveal(path)` of a deep path: opens every ancestor, selects, scrolls into view. → test in Task 3.

---

### Task 1: Rows, folders, open / close, add / remove

**Files:**
- Create: `standalone/tree_row.gd`
- Create: `standalone/animated_tree.gd`
- Modify: `standalone/theme.tres` (variations `TreeRow`, `TreeRowSelected`, `TreeRowLabel`)
- Test: `standalone/animated_tree_check.gd`

**Interfaces:**
- Produces:
  - `class_name TreeRow extends Button`: `var path : String`, `var is_folder : bool`, `func setup(path : String, label : String, is_folder : bool, depth : int) -> void`, `func set_open_look(is_open : bool) -> void` (arrow).
  - `class_name AnimatedTree extends ScrollContainer`:
    - `signal folder_toggled(path : String, is_open : bool)`
    - `signal folder_opening(path : String)`: fired before a folder slides open, so the owner can fill it lazily (rows added during the signal are part of the slide).
    - `func add_row(path : String, parent_path : String, label : String, is_folder : bool, index : int = -1, animate : bool = true) -> void` (`parent_path` `""` = top level)
    - `func remove_row(path : String, animate : bool = true) -> void` (removes its children too)
    - `func set_open(path : String, is_open : bool, animate : bool = true) -> void`
    - `func is_open(path : String) -> bool`
    - `func has_row(path : String) -> bool`
    - `func children_of(path : String) -> Array[String]` (in shown order)
    - `func open_folders() -> Array[String]`
    - `func clear() -> void`

- [ ] **Step 1: Write the failing check** `standalone/animated_tree_check.gd`, a sized tree (`custom_minimum_size = Vector2(300, 400)`), rows `a/` (folder) with `a/x`, `a/y`, then file `b` below:

```gdscript
# folders start closed; the row below sits right under the folder
_expect(not tree.is_open("a/") and _y("b") == _y("a/") + _h("a/"), "starts closed")
# opening slides: b moves down gradually, not in one jump
tree.set_open("a/", true)
await process_frame; await process_frame
var mid : float = _y("b")
_expect(mid > _y("a/") + _h("a/") and mid < _y("a/") + 3 * _h("a/"), "b mid-slide at %.1f" % mid)
await create_timer(Reveal.SECONDS + 0.05).timeout
_expect(is_equal_approx(_y("b"), _y("a/") + 3 * _h("a/")), "open: b below both children")
# reversing mid-way: start closing, reopen before it ends
tree.set_open("a/", false)
await create_timer(0.1).timeout
tree.set_open("a/", true)
await create_timer(Reveal.SECONDS + 0.05).timeout
_expect(tree.is_open("a/"), "reversed mid-way ends open")
# add under an open folder slides in; under a closed folder: no animation, shows on open
tree.add_row("a/z", "a/", "z", false)
_expect(tree.children_of("a/") == ["a/x", "a/y", "a/z"], "added at the end")
tree.add_row("c/", "", "c", true); tree.add_row("c/w", "c/", "w", false)
_expect(not tree.is_open("c/") and tree.has_row("c/w"), "added under closed folder")
# remove: row and its children gone after the slide; removing mid-slide is safe
tree.remove_row("a/")
await create_timer(Reveal.SECONDS + 0.05).timeout
_expect(not tree.has_row("a/") and not tree.has_row("a/x"), "removed with children")
_expect(tree.open_folders() == [], "open folders forgets removed")
```

`_y(path)` / `_h(path)` read the row's `global_position.y` / `size.y`. Also connect `folder_toggled` and expect `["a/", true]` after the first open, and `folder_opening` fired once before it.

- [ ] **Step 2: Run it, expect a parse error** (`AnimatedTree` not defined). Command in Global Constraints.

- [ ] **Step 3: Add theme variations** in `theme.tres`: `TreeRow` (base `Button`: no outline, `normal` empty, `hover` = the `Tree/styles/hovered` box, `pressed` / `focus` empty, left-aligned, content margins 0, `font_size` 14 like `Tree`), `TreeRowSelected` (base `TreeRow`, `normal` / `hover` = `Tree/styles/selected` box), `TreeRowLabel` (base `Label`, `font_color` = `Tree/colors/font_color`, `font_size` 14).

- [ ] **Step 4: Implement `TreeRow`** in `standalone/tree_row.gd`: `theme_type_variation = &"TreeRow"`, `focus_mode = FOCUS_NONE` (the tree holds focus), `text` empty; child `HBoxContainer` (full rect, `mouse_filter` ignore) with a spacer of width `depth * get_theme_constant("item_margin", "Tree")`, a `TextureRect` arrow from `get_theme_icon("arrow" / "arrow_collapsed", "Tree")` (invisible but same width for files, so names line up), the name `Label` (`TreeRowLabel`), and an empty icon `Label` (`TreeRowLabel`) for Task 3. `custom_minimum_size.y` from the HBox's minimum.

- [ ] **Step 5: Implement `AnimatedTree`** in `standalone/animated_tree.gd`. Private state: `_rows : Dictionary` (path → `TreeRow`), `_blocks` (path → outer `Reveal`), `_children_boxes` (folder path → inner `Reveal`), `_parent_of` (path → parent path). `horizontal_scroll_mode` off, the content `VBoxContainer` expands horizontally, `separation` 0. New blocks: outer `Reveal.set_open_now(false)` then `slide(true)` when `animate` and the parent is open; otherwise `set_open_now(true)`. Folders' inner `Reveal` starts `set_open_now(false)`. `remove_row`: `slide(false)`, `queue_free` on its `settled`, erase dictionary entries at once (so `has_row` is false straight away). Clicking a folder row toggles it (`set_open(path, not is_open(path))`), wired with the row's `pressed`.

- [ ] **Step 6: Run the check, expect `FAILURES: 0`.**

- [ ] **Step 7: Commit**

```bash
git add standalone/tree_row.gd standalone/animated_tree.gd standalone/animated_tree_check.gd standalone/*.uid standalone/theme.tres
git commit -m "AnimatedTree: rows, folders sliding open / closed, add / remove"
```

---

### Task 2: Selection, clicks, keyboard

**Files:**
- Modify: `standalone/animated_tree.gd`
- Test: `standalone/animated_tree_check.gd` (add a section)

**Interfaces:**
- Consumes: Task 1's `AnimatedTree` / `TreeRow`.
- Produces on `AnimatedTree`:
  - `signal row_clicked(path : String)`: plain left click on a file (after it's selected)
  - `signal rows_activated(paths : Array[String])`: double-click on a file, or Enter (the selected files; folders left out)
  - `signal row_middle_clicked(path : String)`: file or folder
  - `signal selection_changed`
  - `func selected() -> Array[String]` (in shown order)
  - `func select(path : String) -> void` (only that one)

Rules (Ctrl / Shift like today's explorer): plain click selects only that row; Ctrl+click toggles one row; Shift+click selects from the last plain / Ctrl-clicked row to this one through the *visible* rows. Ctrl / Shift clicks never emit `row_clicked`. A folder row's plain click toggles it (Task 1) and selects it; a double-click's second press on a folder does nothing more. Middle-click doesn't change selection. Keys while the tree has focus (`focus_mode = FOCUS_ALL`): Up / Down move a single selection through visible rows (stop at the ends), Right opens a closed folder / else moves to its first child, Left closes an open folder / else moves to the parent, Enter → `rows_activated`. Removing a selected row drops it from the selection and emits `selection_changed`. Mouse input comes from each row's `gui_input` (emitted before the `Button` handles it).

- [ ] **Step 1: Add the failing checks**, driving rows with `InputEventMouseButton` pushed through `row.gui_input.emit(event)` and keys through `tree._gui_input(event)` after `tree.grab_focus()`:

```gdscript
_click("a/x"); _expect(tree.selected() == ["a/x"] and clicked == ["a/x"], "plain click selects + clicked")
_click("a/y", {"ctrl": true}); _expect(tree.selected() == ["a/x", "a/y"] and clicked.size() == 1, "ctrl adds, no clicked")
_click("b", {"shift": true}); _expect(tree.selected() == ["a/x", "a/y", "b"], "shift range over visible rows")
_click("a/x", {"double": true}); _expect(activated == [["a/x"]], "double-click activates the file")
_click("a/", {}); _click("a/", {"double": true})
await create_timer(Reveal.SECONDS + 0.05).timeout
_expect(not tree.is_open("a/") and activated.size() == 1, "double-click on a folder: one toggle, no activate")
_click("b", {"button": MOUSE_BUTTON_MIDDLE}); _expect(middle == ["b"] and tree.selected() == ["a/"], "middle-click reports, keeps selection")
tree.select("a/"); _key(KEY_DOWN); _expect(tree.selected() == ["b"], "down skips closed folder's rows")
_key(KEY_DOWN); _key(KEY_DOWN); _expect(tree.selected() == ["c/"], "down stops at the last row")
_key(KEY_RIGHT); _expect(tree.is_open("c/"), "right opens"); _key(KEY_RIGHT); _expect(tree.selected() == ["c/w"], "right again: first child")
_key(KEY_LEFT); _expect(tree.selected() == ["c/"], "left: parent")
tree.select("c/w"); tree.remove_row("c/w"); _expect(tree.selected() == [], "removed row leaves selection")
```

(Builder sets up `b`, `c/`, `c/w` so these rows exist; exact fixture is theirs.)

- [ ] **Step 2: Run, expect failures** on the new lines.

- [ ] **Step 3: Implement** the signals, `selected()`, `select()`, click handling and `_gui_input` keys. Selected rows switch `theme_type_variation` to `TreeRowSelected`, others back to `TreeRow`. Visible rows in order = a walk of the content box skipping closed folders' children.

- [ ] **Step 4: Run, expect `FAILURES: 0`.**

- [ ] **Step 5: Commit** `AnimatedTree: selection, clicks, keyboard`.

---

### Task 3: Row looks, reveal, drop target, scroller fade

**Files:**
- Modify: `standalone/animated_tree.gd`, `standalone/tree_row.gd`, `standalone/theme.tres` (variation `TreeRowDropTarget`, base `TreeRow`, `normal` = a `StyleBoxFlat` with a 1px border in the accent colour already used for the drop outline today, `Tree/colors/drop_position_color`)
- Test: `standalone/animated_tree_check.gd` (add a section)

**Interfaces:**
- Consumes: Tasks 1–2.
- Produces on `AnimatedTree`:
  - `func set_row_label_style(path : String, variation : StringName) -> void`: the name label's theme variation (owner's own variations, e.g. an unsaved one in piece 3; `&""` = back to `TreeRowLabel`)
  - `func set_row_icon(path : String, glyph : String) -> void`: text of the icon label after the name (`""` hides it)
  - `func reveal(path : String) -> void`: opens every closed ancestor (animated), selects the row, scrolls it into view once laid out
  - `var can_drop : Callable`: `func(path : String, data : Variant) -> bool`, handed in by the owner; unset = nothing drops
  - `signal dropped(path : String, data : Variant)`
- `EdgeFade.attach(tree)` must work (it's a `ScrollContainer`, `get_v_scroll_bar` exists); the owner attaches it, as `sidebar.gd` does for the other scrollers.

Drop: rows forward `_can_drop_data` / `_drop_data` to the tree (`set_drag_forwarding`). While `can_drop` says yes, that row shows `TreeRowDropTarget`; it goes back when the mouse leaves the row or the drag ends (`NOTIFICATION_DRAG_END` on the tree).

- [ ] **Step 1: Add the failing checks:**

```gdscript
tree.set_row_icon("a/x", ""); _expect(_icon("a/x") == "" and _icon_visible("a/x"), "icon shown")
tree.set_row_icon("a/x", ""); _expect(not _icon_visible("a/x"), "icon hidden")
tree.set_row_label_style("b", &"DimLabel"); _expect(_label("b").theme_type_variation == &"DimLabel", "label style")
# deep reveal opens every ancestor and scrolls
tree.add_row("d/", "", "d", true); tree.add_row("d/e/", "d/", "e", true); tree.add_row("d/e/f", "d/e/", "f", false)
for i in 40: tree.add_row("pad%d" % i, "", "pad", false, 0, false)  # push d/ below the fold
tree.reveal("d/e/f")
await create_timer(Reveal.SECONDS + 0.1).timeout
_expect(tree.is_open("d/") and tree.is_open("d/e/") and tree.selected() == ["d/e/f"], "reveal opens + selects")
_expect(tree.scroll_vertical > 0 and _row_in_view("d/e/f"), "reveal scrolls into view")
# drop
tree.can_drop = func(path : String, data : Variant) -> bool: return data == "ok"
_expect(_row("c/")._can_drop_data(Vector2.ZERO, "ok") and _row("c/").theme_type_variation == &"TreeRowDropTarget", "drop target outlined")
_expect(not _row("b")._can_drop_data(Vector2.ZERO, "no"), "refused data")
_row("c/")._drop_data(Vector2.ZERO, "ok"); _expect(drops == [["c/", "ok"]], "dropped signal")
EdgeFade.attach(tree); await process_frame; _expect(true, "edge fade attached (no errors in output)")
```

`_row_in_view` compares the row's rect with the tree's global rect.

- [ ] **Step 2: Run, expect failures** on the new lines.

- [ ] **Step 3: Implement** in the files above. `reveal` scrolls with `ensure_control_visible(row)` after the ancestors settle (connect to the last opened `Reveal`'s `settled`, or call at once if nothing had to open).

- [ ] **Step 4: Run, expect `FAILURES: 0`.**

- [ ] **Step 5: Commit** `AnimatedTree: icons, label styles, reveal, drop target`.

---

### Task 4: Click-test demo, then docs

The tree isn't in the app until piece 2, so the human partner can't feel it otherwise. A throwaway demo scene, deleted after they've tried it (dead-code rule).

**Files:**
- Create (temporary): `standalone/animated_tree_demo.gd`, `standalone/animated_tree_demo.tscn`: a window-sized `AnimatedTree` filled from this repo's `standalone/` and `docs/` folders (folders lazily on `folder_opening`), `PointerFeel.watch(self)`, `EdgeFade.attach(tree)`, project theme.
- Modify: `docs/features.md` (a short `AnimatedTree` paragraph under the sidebar animation part: what it is, that nothing uses it yet), `docs/tasks.md` (tick).

- [ ] **Step 1: Build the demo.** Run: `godot --path . res://standalone/animated_tree_demo.tscn`.
- [ ] **Step 2: Checkpoint.** The human partner clicks around: folder slide feel, lift / squish, selection, keys. Adjustments come back as small fixes to Tasks 1–3 code (re-run the check after each).
- [ ] **Step 3: Delete the demo files** once they're happy.
- [ ] **Step 4: Update docs and commit** `Docs: AnimatedTree`.
