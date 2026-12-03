# Tree Rows Like the Header, Open View Home / Root / Hidden Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (chosen: native) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Human partner workflow: stop at a checkpoint after each task.

**Goal:** Every tree shows a file as `EXT name` (bold capital extension in an icon-sized column, name without the extension), like the file header; the Open view starts at home, has a home ↔ `/` toggle and a hidden-files tick, and its "more" row looks like a hint, not a file.

**Architecture:** `TreeRow` gets one "column" label before the name: a file's extension (bold, 10px, centred, fixed width) or a folder's glyph. A row can be marked a hint (`AnimatedTree.set_row_hint`): ⋯ in the column, small text. `FileExplorer` filters dot-names unless `show_hidden`; `FilePicker` gets a small row (root toggle + Hidden tick) and remembers both in `layout.cfg`.

**Tech Stack:** Godot 4.7 GDScript; `TreeRow`, `AnimatedTree`, `FileExplorer`, `FilePicker`, `sidebar.tscn`, `theme.tres`.

**Spec:** the 2026-11-07 brainstorm (human partner's requests + my played-back guesses) below.

## Global Constraints

- Decided (human partner): file rows in every animated tree read `EXT name` like the info panel header (bold extension as the icon, name without `.ext`); long extensions: a fixed column of ~4 letters, longer ones cut to their first 4 (`GDSHADER` → `GDSH`).
- Like the header (`CurrentFileLabel.show_path`): no extension, or a dot-file (`.bashrc`) → a dim `TXT` and the whole name.
- My calls (played back): folders keep their folder / open-folder glyph, shown in the same column; the row's label style (unsaved, dim) colours the name only; search-result lists unchanged.
- Decided (human partner): the Open view starts with home as the root; a button switches the root to `/` (and back); a tick next to it shows / hides hidden files and folders; the "more" row gets a ⋯ (or down-arrow) glyph and smaller text than the rows.
- My calls (played back): the root toggle and the Hidden tick sit in a row under the search box; Hidden is off by default; both remembered in `user://layout.cfg` `[open_view] root_slash`, `show_hidden`; "New project+" folder choosing uses the same tick; ⋯ is ``, the hint text 10px.
- Styling in `theme.tres` only: `TreeRowExt` (base `Label`, bold font like `ExtLabel`, size 10, centred), `TreeRowExtDim` (base `TreeRowExt`, alpha 0.5), `TreeRowGlyph` (base `TreeRowLabel`, the folder glyph in the column), `TreeHintLabel` (base `TreeRowLabel`, size 10, dimmed like `DimLabel`).
- Column width: the `TreeRowExt` font's width of `"WWWW"`, measured once and shared (static), not per row.
- Speed: the extra label costs ~40 ms / 300 rows (measured 2026-11-07); the 300-row check stays at ≤ 200 ms. If it's exceeded, stop and report.
- Glyphs as `\uXXXX` escapes; after writing, `grep … | cat -A` (the Write tool turned an escape into the raw glyph once).
- Checks: back up `~/.local/share/godot/app_userdata/TEXTBLOCKS/*.cfg` + `session.json` before any run, restore + `cmp` after; temp folders under `OS.get_cache_dir()`.

## Review Focus

- Names with several dots follow the header rule exactly: `a.tar.gz` → `GZ a.tar`; `.env.local` → `LOCA .env` (basename `.env` isn't empty); `Makefile` / `.bashrc` → dim `TXT` + whole name. → Task 1 test.
- A row's label style (unsaved) changed while the column shows `TXT` dim: the column stays dim, the name takes the style. → Task 1 test.
- Hidden tick toggled while folders are open in the Open view: the listing rebuilds from the root, the active file revealed again. → Task 2 test.
- Root toggle while choosing a folder for "New project+": still folders only. → Task 2 test.
- Home folder doesn't exist / unreadable: falls back to `/`. → Task 2 test.

---

### Task 1: Rows show `EXT name`; hint rows

**Files:**
- Modify: `standalone/tree_row.gd`, `standalone/animated_tree.gd`, `standalone/theme.tres`, `standalone/file_explorer.gd` (more row → `set_row_hint`)
- Test: `standalone/animated_tree_check.gd`, `standalone/file_explorer_check.gd`; adjust checks that read `_name.text` (`open_files_tree_check` compact label, `animated_tree_check` glyph lines)

**Interfaces:**
- `TreeRow`: `static func column_text(file_name : String) -> Array` → `[text, has_extension]` (`"main.gd"` → `["GD", true]`; `"a.tar.gz"` → `["GZ", true]`; `"shader.gdshader"` → `["GDSH", true]`; `"Makefile"` / `".bashrc"` → `["TXT", false]`); `static func shown_name(file_name : String) -> String` (`"main"`, `"a.tar"`, `"Makefile"`, `".bashrc"`); `var _column : Label` (always present), `_name` holds the name only (folders: their label); `func set_hint() -> void`.
- `AnimatedTree`: `func set_row_hint(path : String) -> void`.
- The more row in `FileExplorer`: `set_row_hint(more)` after adding it.

- [ ] **Step 1: Failing checks:** `column_text` / `shown_name` table above (+ `.env.local` per the header rule); a file row's column text `GD`, variation `TreeRowExt`, name `b`; `Makefile` row column `TXT` with `TreeRowExtDim`; folder row column = `FOLDER_GLYPH` (`OPEN_FOLDER_GLYPH` open) with `TreeRowGlyph`, name `c`; columns of a file and a folder row have the same width; `set_row_label_style(b, DimLabel)` changes the name only; hint row: column ``, name label `TreeHintLabel`; explorer's more row is a hint; speed ≤ 200 ms.
- [ ] **Step 2: Run, expect failures. Step 3: Implement** (theme variations; column width static, measured from the `TreeRowExt` font). **Step 4: Run** `animated_tree_check`, `file_explorer_check`, `open_files_tree_check`, `folder_panel_check`, `untitled_drop_check`, `folder_sidebar_check`, `project_bar_check` → `FAILURES: 0`.
- [ ] **Step 5: Commit** `Tree rows show EXT name like the header; hint rows`.

---

### Task 2: Open view — home root, root toggle, Hidden tick

**Files:**
- Modify: `standalone/file_explorer.gd` (`var show_hidden`, `entries(dir, only_folders, show_hidden)`), `standalone/file_picker.gd`, `standalone/sidebar.tscn` (a `PickerOptions` `HBoxContainer` under `SearchBar`: `%RootButton` toggle, `%HiddenToggle` `CheckBox` "Hidden")
- Test: `standalone/file_explorer_check.gd` (entries with hidden), `standalone/folder_sidebar_check.gd` (picker section; backs up / restores `user://layout.cfg` itself)

**Interfaces:**
- `FileExplorer.entries(dir : String, only_folders : bool, show_hidden : bool) -> Array[Array]`; `var show_hidden : bool = false` (takes effect on the next `set_root`).
- `FilePicker`: `static func start_dir_for(home : String, slash : bool) -> String` and `func start_dir() -> String` (home, or `/` when the toggle is pressed or home is missing); toggling either control re-roots (`set_root(start_dir())`) and reveals the active file again; both saved to `layout.cfg` `[open_view]`, loaded in `_ready`. Root button (my call): text `/` when pressed, `~` when not; tooltip "Show the whole disk" / "Show home".

- [ ] **Step 1: Failing checks:** `entries` hides `.hidden.txt` unless `show_hidden`; `FilePicker.open()` → explorer root = `$HOME`; root toggle → `/`, again → home; Hidden tick → `.`-rows appear in home's listing; both survive a fresh `FilePicker` (read back from `layout.cfg`); folder mode + toggle → still folders only; `FilePicker.start_dir_for(home : String, slash : bool) -> String` (static, what `start_dir` uses): a missing home → `/`.
- [ ] **Step 2: Run, expect failures. Step 3: Implement. Step 4: Run** the Task 1 list + `open_file_check`, `sidebar_collapse_check`, `settings_pages_check` (user files backed up) → `FAILURES: 0`; restore + `cmp`.
- [ ] **Step 5: Commit** `Open view: starts at home, root toggle, Hidden tick`.

---

### Task 3: Click-test, then docs (this plan and piece 4)

- [ ] **Step 1: Checkpoint:** the human partner tries the Open view (home, `/`, Hidden, a big folder's ⋯ row) and the `EXT name` rows in all three trees.
- [ ] **Step 2: Docs:** `features.md` (Open view paragraph: AnimatedTree, pages, home / root / Hidden; tree rows `EXT name`; `TreeFade` paragraph removed), `code_rules.md` animation table (every tree is `AnimatedTree`), `open_items.md` (piece 4 done; the folder-projects design complete; decisions), `tasks.md`. Commit `Docs: tree rows, Open view`.
