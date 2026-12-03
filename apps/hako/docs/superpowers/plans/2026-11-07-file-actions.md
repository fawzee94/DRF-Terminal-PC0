# File actions in the folder panel — plan

Right-click a row in a folder project's panel: Cut, Copy, Paste,
Duplicate, Rename…, Set extension…, Close, Delete…. The normal
project's open-files tree gets Close only.

## Decisions (brainstorm, 2026-11-07)

- Full menu in `FolderPanel` only (every file is listed there, so
  results show). `OpenFilesTree`: Close only, for consistency.
- Acts on the whole selection when the clicked row is selected,
  otherwise selects just the clicked row first.
- Delete: always a confirm popup, to the system trash
  (`OS.move_to_trash`). Open tabs of deleted files close; the popup
  names any with unsaved edits.
- Name clashes (Paste, Duplicate): auto-named, `notes copy.md`,
  `notes copy 2.md`; folders `src copy`. No popup.
- Cut + Paste, Rename, Set extension are moves: open tabs follow (edits,
  undo, dirty state kept), the active tab stays active, no tab switch.
- Paste target: a folder row → into it; a file row → its folder. Greyed
  when nothing copied. A folder can't go into itself.
- Clipboard: in-app only. A cut row is dimmed until a paste or another
  cut / copy.
- Rename: one row only; small dialog, name pre-filled with the stem
  selected; dim reason when taken / invalid (`editor.name_problem`).
- Set extension: files only (folders in the selection are skipped,
  greyed if there are no files); field pre-filled with the shared
  extension; dot optional; empty removes it; greyed with the first
  clash shown. Syntax follows the new extension.
- Close: closes open files (a folder: every open file under it); greyed
  when none. Project root: no Cut / Rename / Delete.
- Not now: keyboard shortcuts, the filter results list, system
  clipboard, inline rename.

## Who does what (call down, signal up)

- `FileOps` (new, `standalone/file_ops.gd`, static, reusable): pure
  `copy_name(name, taken)`, `moved_path(path, old, new)`,
  `paste_plan(sources, dir, exists)`; disk `copy_tree(src, dst)`,
  `trash(path)`.
- `AnimatedTree`: new `row_right_clicked(path, at)` signal.
- `FolderPanel`: owns the menu and the clipboard (dims cut rows); emits
  `file_action_requested(action, paths, target)`.
- `OpenFilesTree`: Close-only menu, reuses its close signals.
- `Sidebar`: forwards; `refresh_folder()` calls `check_now()`.
- `Editor`: dialogs (delete confirm, Rename, Set extension), runs the
  disk work, then `DocumentManager.move_document` / `close_document`.
- `DocumentManager.move_document(old, new)`: re-keys a tab (and every
  open file under a moved folder) without writing or switching.

## Tasks

### T1 `FileOps`
- `copy_name`, `moved_path`, `paste_plan` (pure, self-checked);
  `copy_tree` (files and folders), `trash`.
- Check: names (`a.md` → `a copy.md` → `a copy 2.md`, no extension,
  folders, dot files); folder into itself refused; a temp tree copied.

### T2 `DocumentManager.move_document`
- Re-key `code_edits`, `_loaded_text`, `_known_mtime`, `_dirty_paths`,
  the session's per-file view, project paths; re-`configure` syntax for
  the new extension; `active_path` follows if it was the moved one.
- Signals so the sidebar updates (closed old + opened new, no switch),
  session saved once.
- Folder move: every open path under it (`FileOps.moved_path`).
- Check: a dirty, non-active file moved keeps text, undo, dirty; the
  active tab stays active; `.txt` → `.gd` re-highlights; a folder with
  2 open files moves both.

### T3 Menus
- `AnimatedTree.row_right_clicked`; `FolderPanel` menu with the greying
  rules, selection rule, clipboard, dimmed cut rows; `OpenFilesTree`
  Close menu.
- Check: items greyed per case (root, folder, multi-select, empty
  clipboard, nothing open); right-click on an unselected row selects
  it; the right action + paths are emitted.

### T4 Wiring and dialogs
- Sidebar forwards; editor runs Paste / Duplicate (copy or move +
  `move_document`), Delete (confirm → close tabs → trash), Rename and
  Set extension dialogs, Close; then the panel re-syncs.
- Check (temp folder project, user files backed up): each action on
  disk + tabs; delete confirm lists unsaved; Cancel changes nothing.

### T5 Click-test, docs.
