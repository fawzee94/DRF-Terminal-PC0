# Open Files on AnimatedTree Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (chosen: native) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Human partner workflow: stop at a checkpoint after each task.

**Goal:** The open files tree draws with `AnimatedTree` (folders slide, rows lift / squish), keeps every behaviour it has today, and slides a file's row in / out when it's opened / closed; the filter stays instant.

**Architecture:** `OpenFilesTree` becomes a `VBoxContainer` that owns an `AnimatedTree` (composition, like `FolderPanel`). A pure static `layout(paths)` turns the open files into ordered rows (common-parent root, compact folders, sorted); `set_paths(paths, animate)` compares that with what's shown and adds / removes only the rows that differ. Its outside interface stays, so `Sidebar` changes little.

**Tech Stack:** Godot 4.7 GDScript; `AnimatedTree`, `Sidebar`, `theme.tres` (`UnsavedTreeRowLabel` exists).

**Spec:** `docs/superpowers/specs/2026-11-07-folder-projects-design.md` (piece 3) plus the 2026-11-07 brainstorm decisions below.

## Global Constraints

- Decided (human partner): opening / closing a file slides its row (and any folder row that appears / disappears with it); the filter changes rows instantly.
- My calls (played back, approved): no slide when the common parent changes, when switching project, or at startup (whole tree instant); a compact folder splitting / merging slides like any open / close.
- Kept from today (`docs/features.md`, Sidebar paragraph): common parent as root, compact folders (`a/b/c` one row), folders before files, sorted; click a file switches to it; middle-click a file closes it, a folder closes every file under it; Unsaved docs drop on a folder (or a file: its folder); collapsed folders remembered in `user://layout.cfg` `[open_files] collapsed` across rebuilds, filtering and restarts; switching to a file opens its folders; `forget_closed` at quit; folder tooltip = its full path.
- Changed by the swap: folder rows can be selected (AnimatedTree behaviour, as in folder projects); unsaved rows use `UnsavedTreeRowLabel` instead of a colour.
- `OpenFilesTree.FOLDER_GLYPH` / `FILE_GLYPH` / `common_dir` stay (used by `FileExplorer`, `FilePicker`, `ProjectList`) until piece 4. `TreeFade` stays for the File explorer.
- Row keys: files = path, folders = dir + `"/"`.
- Checks: headless, `FAILURES: n`. **Before any check run, copy every file in `~/.local/share/godot/app_userdata/TEXTBLOCKS/` (`*.cfg`, `session.json`) aside; after, copy back and `cmp`.** Run: `timeout 90 godot --headless --path . --script res://standalone/<name>.gd </dev/null 2>&1 | tail -30`.

## Review Focus

- Opening a file in a folder that's collapsed: the row is added without a slide and shows when the folder opens; the folder stays collapsed. → Task 2 test.
- Closing the last file under a compact folder whose sibling stays: the remaining folder re-compacts (label change = remove + add). → Task 2 test.
- Typing in the filter then clearing it: collapsed folders are as before. → Task 1 test.
- Two files with the same name in different folders: distinct rows. → Task 1 test.
- `reveal` of the active file right after it was opened (row still sliding in): it's selected and its folders open. → Task 2 test.

---

### Task 1: OpenFilesTree on AnimatedTree (instant updates)

**Files:**
- Modify: `standalone/open_files_tree.gd` (rewrite inside, keep interface), `standalone/sidebar.tscn` (`OpenFilesTree` node type `VBoxContainer`), `standalone/sidebar.gd` (`mark_unsaved` call, drop it from the `EdgeFade` list), `standalone/animated_tree.gd` (add `set_row_tooltip`)
- Tests: create `standalone/open_files_tree_check.gd`; rewrite `standalone/untitled_drop_check.gd` for the new rows; update `standalone/restore_batch_check.gd:32` (`selected()` instead of `get_selected()`) and `standalone/document_swap_check.gd:61-64` (focus on `open_files_tree._tree`); delete `standalone/open_files_fade_check.gd` (+ `.uid`, its cases move to the new check).

**Interfaces:**
- Consumes: `AnimatedTree` (`add_row`, `remove_row`, `set_open`, `is_open`, `has_row`, `children_of`, `reveal`, `clear`, `set_row_label_style`, `can_drop`, `dropped`, `row_clicked`, `row_middle_clicked`, `folder_toggled`).
- Produces on `OpenFilesTree` (`extends VBoxContainer`):
  - signals unchanged: `file_selected(path)`, `file_close_requested(path)`, `files_close_requested(paths)`, `untitled_dropped(id, dir)`
  - `static func layout(paths : Array[String]) -> Array[Dictionary]`: rows in shown order, each `{key, parent, label, is_folder, dir}`; first row is the root (`label` = root folder's name, `"/"` for `/`), `parent` `""`
  - `func set_paths(paths : Array[String], animate : bool = false) -> void`
  - `func reveal(path)`, `func first_file() -> String`, `func forget_closed(open_paths)` as today
  - `func mark_unsaved(paths : Array[String]) -> void` (replaces `mark_unsaved(path, color)`)
- Produces on `AnimatedTree`: `func set_row_tooltip(path : String, text : String) -> void`
- Update rule (`set_paths`): if the root row's key changed, or the tree is empty → `clear()` and add every row instantly. Otherwise: rows whose `{key, parent, label}` no longer match are removed, missing ones added at their index among siblings; folders get `set_open(key, not dir in collapsed, false)` when added. In Task 1 `animate` is accepted but every change is instant.

- [ ] **Step 1: Write `open_files_tree_check.gd`** (back up `user://layout.cfg` like the old fade check did, restore at the end): `layout` for `/a/x.txt`, `/a/b/c/y.txt`, `/a/b/c/z.txt`, `/a/w/x.txt` → root `a`, then `b/c` (compact) with `y.txt`, `z.txt`, then `w` with `x.txt`, then `x.txt`; same-name files are distinct keys; `set_paths` builds that; collapsing `b/c` saves `/a/b/c` to `layout.cfg` and a new `set_paths` (filter subset, then full again) keeps it collapsed; click a file → `file_selected`; middle-click `b/c` → `files_close_requested([y, z])`; middle-click a file → `file_close_requested`; `first_file()` = `/a/b/c/y.txt`; `reveal(y)` with `b/c` collapsed → opened and selected; `mark_unsaved([y])` → its label `UnsavedTreeRowLabel`, `mark_unsaved([])` back; `forget_closed([x])` drops `/a/b/c`; folder tooltip = dir.
- [ ] **Step 2: Rewrite `untitled_drop_check.gd`** against rows (`_tree._row_can_drop` / `_row_drop`, data `{"untitled": …}` ok, other data refused; drop on folder → its dir, on file → its folder).
- [ ] **Step 3: Run both, expect failures.**
- [ ] **Step 4: Implement** `OpenFilesTree`, `set_row_tooltip`, the scene node type, the sidebar call changes, the two check updates; delete `open_files_fade_check`.
- [ ] **Step 5: Run** `open_files_tree_check`, `untitled_drop_check`, `animated_tree_check`, `folder_sidebar_check`, `restore_batch_check`, `document_swap_check`, `sidebar_collapse_check` (user files backed up) → all `FAILURES: 0`.
- [ ] **Step 6: Commit** `Open files tree on AnimatedTree`.

---

### Task 2: Slide rows on open / close

**Files:**
- Modify: `standalone/open_files_tree.gd`, `standalone/sidebar.gd`
- Test: `standalone/open_files_tree_check.gd` (add a section), `standalone/folder_sidebar_check.gd` (add a section)

**Interfaces:**
- `OpenFilesTree.set_paths(paths, animate)`: with `animate` true, adds / removes go through `AnimatedTree`'s animated `add_row` / `remove_row` (a row under a collapsed folder is added without a slide — AnimatedTree already does that); a root change is still instant.
- `Sidebar._refresh_now`: `animate` = same project as the last refresh **and** same filter text as the last refresh **and** the tree wasn't empty. Keeps `_last_filter : String` and `_last_project : int`.

- [ ] **Step 1: Add failing checks:** open-files check — `set_paths(+/a/b/c/v.txt, true)` → the new row's block `is_sliding()`; removing it with `true` → row gone from `children_of` at once and its block sliding; closing `/a/w/x.txt` (the only file in `w`) → `w/` row slides out too; closing `z.txt` and `v.txt` so `b/c` holds one file and a new sibling appears elsewhere → the compact label updates (remove + add); a path under the collapsed `b/c` → added, no slide, `b/c` stays collapsed; adding `/elsewhere/q.txt` (root changes) → no block sliding; `reveal` of a just-added sliding row → selected. Sidebar check — `show_projects` + `add_document` in the same project → the new row slides; typing in the filter → no row slides; switching project → no row slides.
- [ ] **Step 2: Run, expect failures. Step 3: Implement. Step 4: Run the Task 1 list again, expect `FAILURES: 0`** (user files backed up / restored / `cmp`).
- [ ] **Step 5: Commit** `Open files tree: rows slide in / out on open / close`.

---

### Task 3: Click-test, then docs

- [ ] **Step 1: Checkpoint:** the human partner runs the app (`godot --path .`): opens / closes files, collapses folders, filters, middle-clicks folders, drags an Unsaved doc onto a folder, restarts.
- [ ] **Step 2: Docs:** `features.md` (Sidebar paragraph: the tree is an `AnimatedTree`; slides on open / close; `TreeFade` now only the File explorer; animation standards table in `code_rules.md`), `open_items.md` (decision; piece 4 stays open), `tasks.md`. Commit `Docs: open files tree on AnimatedTree`.
