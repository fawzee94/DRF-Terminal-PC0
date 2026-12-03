# File Explorer on AnimatedTree Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (chosen: native) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Human partner workflow: stop at a checkpoint after each task.

**Goal:** The Open view's file explorer draws with `AnimatedTree` like the other trees, stays usable on huge folders (first 300 entries, then a "more" row that loads the next 300), and `TreeFade` goes away.

**Architecture:** First make `AnimatedTree` cheap enough for big listings (no sibling re-scan on append, fewer nodes per row). Then `FileExplorer` becomes a `VBoxContainer` owning an `AnimatedTree` (composition, like `OpenFilesTree` / `FolderPanel`), keeping its outside interface (`set_root`, `reveal`, `root_dir`, `folders_only`, `files_activated`, `folder_activated`) so `FilePicker` barely changes. A folder lists lazily, capped at `PAGE_SIZE`; a last "more" row (a plain row with its own key) loads the next page.

**Tech Stack:** Godot 4.7 GDScript; `AnimatedTree`, `TreeRow`, `FilePicker`, `Sidebar`.

**Spec:** `docs/superpowers/specs/2026-11-07-folder-projects-design.md` (piece 4) plus the 2026-11-07 brainstorm decisions below.

## Global Constraints

- Decided (human partner): fix the slowness and cap big folders; a folder shows its first 300 entries, then a row "N more — click to load, or use the search"; clicking it slides the next 300 in (the row updates, or goes when nothing's left).
- Measured 2026-11-07 (headless): today 500 rows 0.46 s, 5,000 rows 14 s (sibling re-scan per add, O(n²)); with the re-scan skipped on append, 300 rows 0.24 s, 2,000 rows 1.4 s (~0.6 ms a row). Target after Task 1: **300 rows added + first frame ≤ 0.1 s**. If it can't be reached, stop at the Task 1 checkpoint with the numbers and offer a smaller page. Outcome: 155 ms (a button + box + one label is ~62 ms per 300 by itself); the human partner kept pages of 300 and accepted ~0.15 s; the check's limit is 0.2 s.
- My calls (played back, approved): natural order, folders first (today: disk order); arrow keys skip the "more" row, Enter / click on it loads more; the Open view's listing slides in (the root row opening) instead of the old whole-listing fade; no live updates in the Open view (none today).
- Kept from today: starts at `/`; hidden files listed; broken symlinks left out (`FileAccess.file_exists`); click selects a file / toggles a folder; Ctrl / Shift-click multi-select; double-click / Enter open the selected files (`files_activated`); `folders_only` lists folders only and double-click / Enter on a folder emits `folder_activated`; `reveal(path)` opens the folders down to the active file and selects it (listing each folder on the way — and, if the file is past a page, loading pages until it's shown).
- `TreeFade`, `tree_fade_check.gd`, `file_explorer_fade_check.gd` (+ `.uid`) are deleted (dead-code rule). `OpenFilesTree.FOLDER_GLYPH` / `FILE_GLYPH` are deleted; their users take `TreeRow.FOLDER_GLYPH` / `FILE_GLYPH` (+ `" "` where a space followed).
- Row keys in the explorer: files = path, folders = path + `"/"`, the "more" row = folder key + `"\n more"` (can't collide with a path).
- Checks: headless, `FAILURES: n`; before any run copy `~/.local/share/godot/app_userdata/TEXTBLOCKS/*.cfg` and `session.json` aside, after copy back and `cmp`. Explorer checks use a temp folder under `OS.get_cache_dir()`, deleted at the end.

## Review Focus

- A folder of exactly 300 entries: no "more" row. → Task 2 test.
- Loading the last page: the "more" row goes, nothing duplicated. → Task 2 test.
- `reveal` of a file at position 650 of a big folder: pages load until it's there, selected. → Task 2 test.
- Shift-click range across a "more" row: the row isn't selected or activated. → Task 2 test.
- An unreadable folder (permission denied): opens empty, no error. → Task 2 test.

---

### Task 1: AnimatedTree fast enough for big folders

**Files:**
- Modify: `standalone/animated_tree.gd`, `standalone/tree_row.gd`
- Test: `standalone/animated_tree_check.gd` (add a timing section)

**Interfaces:** unchanged; `AnimatedTree` keeps every public method and signal.

- [ ] **Step 1: Add the timing check:** a folder with 300 rows added (`animate` false) then `await process_frame`; print the ms; expect ≤ 100. Also 2,000 rows printed (no limit, for the record).
- [ ] **Step 2: Run it, expect the 300-row expectation to fail** (~240 ms after only the append fix; more before it).
- [ ] **Step 3: Cut the cost**, measuring after each change:
  - `_insert`: no `children_of` when `index < 0` (append).
  - `_parent_of`: a `_parents` dictionary kept by `add_row` / `_forget` instead of scanning every folder.
  - `TreeRow`: no hidden icon `Label` until `set_icon` first gets a glyph; glyph and name in one `Label` unless `set_label_style` needs both (they share the style already: one label is enough); look up theme values once per row, not per call.
  - Anything the profiler (or timing prints) shows next.
  - Checks that read `TreeRow._glyph` / `_name` / `_icon` (`animated_tree_check`, `folder_panel_check`, `open_files_tree_check`, `project_bar_check`) follow whatever the row keeps; their meaning (glyph shown, unsaved / dim style, icon text) stays tested.
- [ ] **Step 4: Run `animated_tree_check`, `open_files_tree_check`, `folder_panel_check`, `untitled_drop_check`, `folder_sidebar_check`** → `FAILURES: 0`, timing ≤ 100 ms. If the target isn't met: **stop**, report the numbers, offer a smaller `PAGE_SIZE`.
- [ ] **Step 5: Commit** `AnimatedTree: fast enough for big folders`.

---

### Task 2: FileExplorer on AnimatedTree, paged

**Files:**
- Modify: `standalone/file_explorer.gd` (rewrite inside), `standalone/sidebar.tscn` (`FileExplorer` node type `VBoxContainer`), `standalone/sidebar.gd` (drop it from the `EdgeFade` list; the explorer attaches its own), `standalone/file_picker.gd` (`TreeRow.FILE_GLYPH`), `standalone/open_files_tree.gd` (delete the glyph constants)
- Delete: `standalone/tree_fade.gd`, `tree_fade_check.gd`, `file_explorer_fade_check.gd` (+ `.uid`s)
- Test: create `standalone/file_explorer_check.gd`; update `standalone/folder_sidebar_check.gd` (it emits `folder_activated` — still valid)

**Interfaces:**
- Produces on `FileExplorer` (`extends VBoxContainer`): `const PAGE_SIZE : int = 300`; `signal files_activated(paths : Array[String])`, `signal folder_activated(path : String)`; `var root_dir : String`, `var folders_only : bool`; `func set_root(dir : String) -> void` (root row added, then opened with a slide); `func reveal(path : String) -> void`; `static func entries(dir : String, folders_only : bool) -> Array[Array]` (`[name, is_folder]`, folders first, natural order, broken symlinks left out; empty for an unreadable folder).
- "More" row: label `"%s more — click to load, or use the search"` (thousands grouped like the word count, e.g. `18,622`); a click or Enter on it adds the next page (sliding) before it and updates / removes it. It never appears in `selected()` results the explorer emits.

- [ ] **Step 1: Write the failing check** (temp folder: `big/` with 650 files `f000.txt`…`f649.txt`, `exact/` with 300, `sub/a.txt`, `.hidden.txt`, a broken symlink `dead` → `nowhere`, an unreadable folder `locked/` (chmod 000; restored before delete)): `entries` order and symlink / hidden rules; `set_root(base)` → root open, `big/` closed; opening `big/` → 300 file rows + a more row reading `350 more — …`; clicking it → 600 + `50 more`; again → 650, no more row, no duplicates; `exact/` → 300, no more row; `reveal(big/f640.txt)` on a fresh root → loaded, selected; plain click file → selected only, nothing emitted; Ctrl-click two files then Enter → `files_activated([both])`; Shift-click from `f001` across into the more row's neighbourhood → more row not in the emitted paths; `folders_only` → no file rows, double-click `sub/` → `folder_activated(base/sub)`; opening `locked/` → empty, no `SCRIPT ERROR`.
- [ ] **Step 2: Run, expect failures. Step 3: Implement**, delete `TreeFade` and its checks, move the glyph users.
- [ ] **Step 4: Run** `file_explorer_check`, `folder_sidebar_check`, `animated_tree_check`, `open_files_tree_check`, `folder_panel_check`, `untitled_drop_check`, `project_bar_check`, and (user files backed up) `open_file_check`, `sidebar_collapse_check`, `settings_pages_check` → `FAILURES: 0`; restore + `cmp`.
- [ ] **Step 5: Commit** `File explorer on AnimatedTree, big folders paged`.

---

### Task 3: Click-test, then docs

- [ ] **Step 1: Checkpoint:** the human partner opens the Open view (`godot --path .`): browses, opens `/nix/store`, loads more, multi-selects and opens files, uses "New project+".
- [ ] **Step 2: Docs:** `features.md` (Open view paragraph; `TreeFade` paragraph replaced), `code_rules.md` animation table (the tree row: every tree is `AnimatedTree`), `open_items.md` (piece 4 done; the folder-projects design complete), `tasks.md`. Commit `Docs: file explorer on AnimatedTree`.
