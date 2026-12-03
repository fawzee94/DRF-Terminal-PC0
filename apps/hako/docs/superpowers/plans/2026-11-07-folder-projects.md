# Folder Projects Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (chosen: native) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Human partner workflow: stop at a checkpoint after each task.

**Goal:** Projects rooted at a folder: the sidebar shows the whole folder in an `AnimatedTree`, live, with per-project hidden-file / extension filters; files open on click.

**Architecture:** Project data stays plain dictionaries in `ProjectList`; a folder project is one with a `root` key, and the pure routing rule (`project_for`) decides which project a newly opened file joins. A new `FolderPanel` (a `VBoxContainer` that owns an `AnimatedTree` and a search-results list) shows one folder project: lists folders lazily, filters, marks open files, polls expanded folders once a second. The sidebar shows `FolderPanel` instead of `OpenFilesTree` when the current project has a root; the editor glues signals to `DocumentManager` as today.

**Tech Stack:** Godot 4.7 GDScript; `AnimatedTree`, `ProjectList`, `DocumentManager`, `FilePicker` / `FileExplorer`, `FileSearch`, `ProjectBar`, `theme.tres`.

**Spec:** `docs/superpowers/specs/2026-11-07-folder-projects-design.md` (section 2)

## Global Constraints

- Folder project defaults: `show_hidden` false, `hide_extensions` true, `hidden_extensions` `[]`; name = root folder's name (`"/"` for `/`), renamable, never follows the folder afterwards.
- A file outside the root opens in the folder project's one shared ordinary project (`outside_of` = root), created on first use, recreated if closed.
- A file inside some folder project's root joins it (deepest root wins), from anywhere. Files already open elsewhere stay put; a restored session keeps files where they were saved.
- Nothing opens on its own. Plain click on a file opens it; Ctrl / Shift-click only select; Enter / double-click open the selection; middle-click a file closes it, a folder closes the open files under it.
- An open file always has a row: if it's hidden by a filter or gone from disk, its row stays (dimmed `DimLabel` when gone) until it closes. Narrowed from the spec: a file deleted outside is only dimmed, not turned "unsaved" (that needs new dirty rules in `DocumentManager`; saving recreates the file anyway).
- Live check: every 1.0 s (`FolderPanel.CHECK_SECONDS`), re-list the root and each *expanded* folder only.
- Filter bar in a folder project: background search of the whole root, same visibility rules, flat list; click opens.
- Open-file icon: `""` (written as an escape). Unsaved rows: theme variation `UnsavedTreeRowLabel` (font colour = `Documents/colors/unsaved`).
- Out of scope: file operations from the tree, reload prompts beyond today's, compact folders in folder projects (my call: IDE-style, one folder per row).
- Style through `theme.tres` only; script section order and teaching-comment rules from `docs/code_rules.md` and `~/Claude/CLAUDE.md`.
- Checks: headless `extends SceneTree` scripts, `FAILURES: n`, no `assert`; a check that builds the editor backs up and restores `user://session.json` and forces the layout options it relies on (memory: headless tests overwrite session). Temp folders go under `OS.get_cache_dir()` + a unique name, deleted at the end.
- Run a check: `timeout 90 godot --headless --path . --script res://standalone/<name>.gd </dev/null 2>&1 | tail -30`; pass = `FAILURES: 0`, no `SCRIPT ERROR`.

## Review Focus

- Root folder deleted or unreadable while the project is open: panel empties, no errors each second. → test in Task 3.
- A folder with a few hundred entries expanded: the 1 s check must not rebuild rows that didn't change. → test in Task 3 (row node identity kept).
- Changing filters while folders are open and files are open: open folders stay open, open files keep rows. → test in Task 2.
- Opening a file inside root while another *ordinary* project is current: switches to the folder project. → test in Task 1.
- Closing the shared outside project, then opening another outside file: a new one is made, linked again. → test in Task 1.

---

### Task 1: Folder project data, routing, session

**Files:**
- Modify: `standalone/project_list.gd`, `standalone/document_manager.gd`
- Test: `standalone/project_list_check.gd` (new, pure), `standalone/folder_project_check.gd` (new, builds `DocumentManager` like `open_file_check.gd`)

**Interfaces:**
- Produces on `ProjectList`:
  - `static func is_folder(project : Dictionary) -> bool` (has `root`)
  - `static func parse_extensions(text : String) -> Array[String]`: split on spaces / commas, lowercase, leading dot added, duplicates and empties dropped. `"uid .Import, .uid"` → `[".uid", ".import"]`.
  - `func add_folder(root : String) -> int`: appends `{name, paths: [], active: "", root, show_hidden: false, hide_extensions: true, hidden_extensions: [], open_folders: []}`
  - `func project_for(path : String) -> int`: the rules in Global Constraints; returns `-1` when the outside project must be made
  - `func add_outside(root : String) -> int`: an ordinary project with `outside_of: root`, empty name (named by its first file as today)
  - `func set_option(index : int, key : String, value : Variant) -> void`: replaces the value (copy, never edits a handed-in array)
  - `from_data` keeps every saved key except `paths` (starts empty) — folder fields and `outside_of` survive restarts
- Produces on `DocumentManager`:
  - `func new_folder_project(root : String) -> void` (adds, switches, saves)
  - `func set_project_option(index : int, key : String, value : Variant) -> void` (sets, `projects_changed`, saves)
  - routing in `_register_document`: for absolute ids and not `_restoring`, `projects.current = projects.project_for(id)` (making the outside project on `-1`) before `add_path`. `save_as` goes through it, so an Untitled saved outside the root moves.

- [ ] **Step 1: Write `project_list_check.gd`** with: `parse_extensions` example above; `add_folder("/tmp/x/game")` → name `"game"`, defaults; `project_for` cases: path already open in project 0 → 0; inside `/tmp/x/game` while project 0 current → folder index; nested roots `/tmp/x` and `/tmp/x/game`, path `/tmp/x/game/a.gd` → the `/tmp/x/game` one; current folder project, outside path, no linked project → `-1`; after `add_outside("/tmp/x/game")` → that index; current ordinary project, outside path → current; `from_data(to_data())` keeps `root`, `hidden_extensions`, `outside_of`, paths empty; `set_option` on `hidden_extensions` doesn't change the array passed in.
- [ ] **Step 2: Run it, expect failures** (missing functions).
- [ ] **Step 3: Implement `ProjectList` changes.**
- [ ] **Step 4: Write `folder_project_check.gd`** (temp folder with `a.gd`, `sub/b.gd`; an outside file in another temp folder): `new_folder_project(root)` → current is the folder project; `open_file(root/a.gd)` from an ordinary current project → joins the folder project and it's current; outside file while folder project current → lands in a new project with `outside_of == root`, a second outside file → the same one; close that project, open a third outside file → a new linked one; Untitled `save_as` outside the root → moves to the outside project; `save_session` + a fresh `restore_session` keep each file in its saved project and the folder fields.
- [ ] **Step 5: Run, expect failures; implement `DocumentManager` changes; run both checks, expect `FAILURES: 0`.** Also re-run `open_file_check`, `restore_batch_check`, `untitled_drop_check`.
- [ ] **Step 6: Commit** `Folder projects: data, routing, session`.

---

### Task 2: FolderPanel — listing, filters, open files, clicks

**Files:**
- Create: `standalone/folder_panel.gd`
- Modify: `standalone/theme.tres` (`UnsavedTreeRowLabel`, base `TreeRowLabel`, `font_color` = the `Documents/colors/unsaved` value)
- Test: `standalone/folder_panel_check.gd` (new; temp folder `.hidden/`, `.env`, `a.gd`, `a.gd.uid`, `B.txt`, `sub/c.gd`, `sub/deep/d.gd`)

**Interfaces:**
- Consumes: `AnimatedTree` (`add_row`, `remove_row`, `set_open`, `open_folders`, `children_of`, `has_row`, `reveal`, `set_row_icon`, `set_row_label_style`, `can_drop`, signals), `ProjectList.is_folder`.
- Produces: `class_name FolderPanel extends VBoxContainer`
  - `const OPEN_GLYPH : String = ""`
  - `signal file_clicked(path : String)`, `signal files_activated(paths : Array[String])`, `signal file_close_requested(path : String)`, `signal files_close_requested(paths : Array[String])` (middle-click on a folder: the open files under it), `signal open_folders_changed(folders : Array[String])`, `signal untitled_dropped(id : String, dir : String)`
  - `func show_project(project : Dictionary, open_paths : Array[String]) -> void`: new root → rebuild (root row open, then the saved `open_folders` opened without animation); same root, filter fields changed → rebuild keeping open folders; otherwise only icons / kept rows update. Rebuilds don't animate.
  - `func reveal(path : String) -> void`: adds missing ancestor rows (lazy) then `AnimatedTree.reveal`
  - `func mark_unsaved(paths : Array[String]) -> void`: those rows `UnsavedTreeRowLabel`, other files back
  - `static func is_shown(name : String, project : Dictionary) -> bool`: pure filter (dot-names need `show_hidden`; extension in `hidden_extensions` hidden while `hide_extensions`; case-insensitive extension, matched on the last dot: `a.gd.uid` → `.uid`)
  - `static func listing(dir : String, project : Dictionary) -> Array[Array]`: `[name, is_dir]` pairs, folders first, then `naturalnocasecmp_to` order, filtered by `is_shown`, symlinked folders included but not followed into loops (they list like folders; my call)
- Row keys: absolute paths; folders get a trailing `/` so a folder and file can't collide. Root row label = project name.
- `can_drop` = `data is Dictionary and data.has("untitled")` (same as `OpenFilesTree`); a drop on a file means its folder.

- [ ] **Step 1: Write the failing check:** `is_shown` table (`.env` hidden by default, shown with `show_hidden`; `a.gd.uid` hidden with `[".uid"]` + `hide_extensions`, shown with `hide_extensions` false; `README` with no extension shown); `listing` order (`sub/` first, then `a.gd`, `B.txt`); `show_project` builds root open, `sub/` closed; opening `sub/` lazily lists `c.gd` and `deep/`; `open_paths` with `a.gd.uid` hidden → its row is kept, with `OPEN_GLYPH`; closing it (new `show_project` without it) drops icon and row; filter toggle with `sub/` open keeps it open; `file_clicked` on a plain click, nothing on Ctrl-click; middle-click `sub/` with `sub/c.gd` open → `files_close_requested([.../sub/c.gd])`; `reveal(sub/deep/d.gd)` before `deep/` was ever listed → selected; `mark_unsaved` sets the variation; untitled drop on `sub/c.gd` → `untitled_dropped(id, .../sub)`; `open_folders_changed` fires on toggle.
- [ ] **Step 2: Run, expect failures.**
- [ ] **Step 3: Theme variation, then implement `FolderPanel`** (the `AnimatedTree` is a child, `size_flags_vertical` expand; an `ItemList` for Task 5 is created hidden now).
- [ ] **Step 4: Run, expect `FAILURES: 0`.**
- [ ] **Step 5: Commit** `FolderPanel: a folder project's tree`.

---

### Task 3: FolderPanel — live updates

**Files:**
- Modify: `standalone/folder_panel.gd`
- Test: `standalone/folder_panel_check.gd` (add a section)

**Interfaces:**
- Produces: `const CHECK_SECONDS : float = 1.0`; `func check_now() -> void` (what the `Timer` calls; public so the check needn't wait)
- Algorithm: for the root and each `open_folders()` entry, `listing()` vs `children_of()`: remove rows no longer listed (animated) unless the path is an open file — then keep it and dim it (`DimLabel`) when it's gone from disk; add new ones at their sorted index among the shown rows (animated). Rows that didn't change are left alone (same node). A root that no longer exists → tree emptied once, no errors on later checks. The timer runs only while the panel is visible in the tree.

- [ ] **Step 1: Add failing checks:** create `new.gd` and `newdir/` on disk → after `check_now()` both rows exist, `new.gd` at index after `a.gd`; `a.gd`'s row node is the same object as before; delete `B.txt` → row gone; an open file deleted on disk → row kept, `DimLabel`; a new file inside a *closed* folder → no row until opened; remove the whole root → `check_now()` twice, no `SCRIPT ERROR`, tree empty.
- [ ] **Step 2: Run, expect failures. Step 3: Implement. Step 4: Run, expect `FAILURES: 0`.**
- [ ] **Step 5: Commit** `FolderPanel: live updates from disk`.

---

### Task 4: Wiring — New project+, folder pick, sidebar, project menu

**Files:**
- Modify: `standalone/sidebar.gd`, `standalone/sidebar.tscn` (`%FolderPanel` after `OpenFilesTree`, hidden; `EdgeFade` on its tree), `standalone/file_picker.gd`, `standalone/file_explorer.gd`, `standalone/project_bar.gd`, `standalone/editor.gd`
- Test: `standalone/project_bar_check.gd` (add a section), `standalone/folder_project_check.gd` (add an editor-level section)

**Interfaces:**
- `Sidebar`: `signal folder_project_requested(root : String)`, `signal project_option_changed(index : int, key : String, value : Variant)`, `signal hidden_extensions_requested(index : int)`. Right-click on `NewProjectButton` → `PopupMenu` with "New project" (as today) and "New project+" (opens the Open view in folder mode). `show_projects`: a folder project shows `FolderPanel` (via `show_project`) and hides `OpenFilesTree`; the Unsaved list and filter bar stay. `reveal` / `_show_dirty` also go to `FolderPanel`. `FolderPanel` signals map to the existing `document_selected` (click: open-or-switch through `file_open_requested`), `document_close_requested`, `documents_close_requested`, `untitled_dropped`; `open_folders_changed` → `project_option_changed(current, "open_folders", folders)`.
- `FilePicker`: `signal folder_picked(path : String)`, `func open_folder_pick() -> void`: search bar hidden, `FileExplorer.folders_only = true`, view title "Choose folder"; double-click / Enter on a folder (or the root) emits `folder_picked`; Esc / ← cancels as today. Leaving the view resets the mode.
- `FileExplorer`: `var folders_only : bool = false` (files skipped in `_populate`); `signal folder_activated(path : String)` when activation hits a folder.
- `ProjectBar`: the right-click menu, for a folder project only, adds check items "Show hidden files", "Hide extensions" and an item "Hidden extensions…" (built per popup from `_projects[index]`); emits `project_option_changed(index, key, !current)` / `hidden_extensions_requested(index)`.
- `Editor`: connects `folder_project_requested` → `document_manager.new_folder_project`, `project_option_changed` → `set_project_option`, `hidden_extensions_requested` → a small dialog like `_ask_name_and_save`: one `LineEdit` (current list joined with spaces, placeholder `.uid .import`), Enter / OK saves `ProjectList.parse_extensions(text)`, Esc cancels.

- [ ] **Step 1: Add failing checks:** `project_bar_check`: ordinary project menu has 2 items, folder project menu has the 3 extra with check states from data; toggling emits `project_option_changed(i, "show_hidden", true)`. `folder_project_check` (editor scene, session backed up): `new_folder_project` → `FolderPanel` visible, `OpenFilesTree` hidden; switching to an ordinary project swaps back; clicking a file row in the panel opens it; `FilePicker.open_folder_pick()` then activating a folder emits `folder_picked`; `set_project_option(i, "hidden_extensions", [".uid"])` hides `.uid` rows.
- [ ] **Step 2: Run, expect failures. Step 3: Implement. Step 4: Run, expect `FAILURES: 0`;** re-run `project_bar_check`, `sidebar_collapse_check`, `untitled_drop_check`, `open_files_fade_check`, `file_explorer_fade_check`.
- [ ] **Step 5: Commit** `Folder projects: New project+, folder pick, sidebar, project menu`.

---

### Task 5: Filter bar searches the whole folder

**Files:**
- Modify: `standalone/file_search.gd`, `standalone/folder_panel.gd`, `standalone/sidebar.gd`
- Test: `standalone/folder_panel_check.gd` (add a section)

**Interfaces:**
- `FileSearch`: `var root : String = ""` (empty = today's home + `/` scan), `var keep : Callable` (`func(name : String) -> bool`, empty = keep all), applied to files and folders while scanning. Set before `search()`. `keep` is a bound pure static (`FolderPanel.is_shown.bind(...)`), safe on the thread.
- `FolderPanel`: `func filter(query : String) -> void`: empty → tree shown, list hidden; else list shown (`FILE_GLYPH name  folder-relative-to-root`), tree hidden, results from its own `FileSearch` child with `root` / `keep` from the project. Click on a result → `file_clicked`; `func first_result() -> String`.
- `Sidebar`: in a folder project the filter text goes to `FolderPanel.filter`; Enter opens `first_result()`; Esc clears (as today).

- [ ] **Step 1: Add failing checks:** `filter("d.gd")` finds `sub/deep/d.gd` though `deep/` was never opened; `filter("uid")` finds nothing with `.uid` hidden; `filter("")` brings the tree back with open folders unchanged. Wait for results with `create_timer(FileSearch.DEBOUNCE_SECONDS + 0.3)`.
- [ ] **Step 2: Run, expect failures. Step 3: Implement. Step 4: Run, expect `FAILURES: 0`;** re-run `open_file_check` (Open view search still scans home + `/`).
- [ ] **Step 5: Commit** `Folder projects: the filter searches the whole folder`.

---

### Task 6: Click-test, then docs

- [ ] **Step 1: Checkpoint:** the human partner runs the app (`godot --path .`), makes a folder project from their Godot project, tries clicks, ticks, extensions, the filter, and creating / deleting files from outside. Fixes come back to Tasks 1–5's code with their checks re-run.
- [ ] **Step 2: Docs:** `features.md` (folder projects paragraph under projects), `open_items.md` (decision + my calls), `tasks.md` ticks. Commit `Docs: folder projects`.
