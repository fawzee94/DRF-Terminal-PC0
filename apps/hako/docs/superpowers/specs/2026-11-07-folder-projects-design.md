# Folder projects and an animated tree

## Why

The human partner wants to open a whole folder (first use: their Godot
project, a few hundred files) as a project and browse it like an IDE,
instead of a tree that only shows already-open files.
They are also unhappy with how sidebar trees animate today: a Godot
`Tree` draws its own rows, so `TreeFade` can only fade text, and the
rows below a folder jump. A tree built from real Controls fixes that,
and will later replace both existing trees for consistency.

## Order (four separate pieces, each finished before the next)

1. **AnimatedTree**: the new tree component, built and checked alone.
2. **Folder projects**: use AnimatedTree from day one.
3. Swap AnimatedTree into the Open files tree (`OpenFilesTree`).
4. Swap AnimatedTree into the File explorer (`FileExplorer`, Open view).

Pieces 3 and 4 get their own short brainstorm when reached; this
document fixes only what they require of AnimatedTree.

## 1. AnimatedTree

A tree made of ordinary Controls, one row per item.

**Opening / closing a folder** animates like `Reveal` (decided): the
folder's children sit in a box whose height grows / shrinks while they
fade, 0.45 s ease-out (0.3 s until the click-test), reversible mid-way. Rows below slide because they
are normal layout. Reuse `Reveal` itself for the children box.
(Research 2026-11-07: no Godot addon offers an animated Control tree;
tweening a clipping box's height is the common approach, which is what
`Reveal` does.)

**Rows answer the pointer like buttons** (decided): lift on hover,
squish on press, through `PointerFeel`, same as every button. Unsaved
rows keep their colour (Peach).

**Must support, so pieces 3 and 4 can swap it in** (my call, from what
the two trees do today, see `docs/features.md`):
- folder arrow, indentation, compact folders (`a/b/c` on one row)
- row colour per item, an optional icon beside the name
- click / double-click / Enter / middle-click reported as signals;
  the owner decides what they mean
- selection, with Ctrl / Shift multi-select
- arrow keys: up / down move, left / right close / open
- drop target: reports the row under the mouse and outlines it in the
  accent colour during a drag (Unsaved docs dropped onto folders)
- lazy children: a folder can be filled the first time it opens
  (explorer starts at `/`)
- remembered collapsed folders handed in / reported out (the owner
  saves them; today `user://layout.cfg`)
- add / remove / rename a single row without rebuilding the whole tree
  (needed by the live folder check), animated like open / close
- reveal a path: expand its folders and scroll to it
- scroller top / bottom fade (`EdgeFade`) like every other scroller

Not required: columns, inline editing, a row lifting while being dragged.

Style through `theme.tres` only (project `code_rules.md`), with a type
variation for rows.

Check: a headless `animated_tree_check.gd` covering open / close
mid-way reversal, add / remove under an open folder, keyboard moves,
multi-select.

## 2. Folder projects

**Creating.** Right-click the toolbar's new-project button
(`NewProjectButton`) → a small menu: "New project" (today's empty
project) and "New project+" (decided). "New project+" asks for a root
folder, then creates the project named after the folder (decided).
Plain left-click keeps making an ordinary project.
My call: the folder is picked in the app's own Open view (File
explorer) in a "choose folder" mode, so it looks like the rest of the
app; Esc / ← cancels and nothing is created.

**Renaming / closing** work as for any project (double-click, right-click
menu, middle-click). The name never follows the folder afterwards.

**The panel** shows the whole root folder, subfolders included, in an
AnimatedTree (decided). Nothing opens on its own (decided). Clicking a
file opens it (decided) and makes it the active document. My call:
Ctrl / Shift-click only select; Enter opens the selection; middle-click
on a folder closes the open files under it, like today. An open file
shows an icon beside its name (decided); closing the file removes the
icon, the row stays (decided). My calls: the icon is a small Nerd Font
glyph written as a `\uXXXX` escape; the active file's row is selected;
folders start collapsed except the root; middle-click on an open file
closes it, like today.

**Visibility, per project** (decided): two ticks and a list.
- "Show hidden files": dot-files and dot-folders.
- "Hide extensions": hides every file whose extension is in the
  project's list, e.g. `.uid .import`.
My call: both ticks and a "Hidden extensions…" entry live in that
project button's right-click menu (beside Rename and Close). The entry
opens a small dialog like "Save in <folder>": one line, extensions
separated by spaces, Enter saves, Esc cancels. Defaults for a new
folder project: hidden files off, "Hide extensions" on, list empty.

**Live updates** (decided: files / folders made, deleted or renamed
outside show up). My call: Godot has no folder-change event, so a small
checker re-lists each *expanded* folder about once a second and applies
the difference as row adds / removes (animated). Collapsed folders are
read when opened. Directory Watcher (MIT addon) was looked at and
rejected: it doesn't look into subfolders and is built around `res://`.
A file changed outside while open (reload prompt) is out of scope.

**Edges.**
- Opening a file outside the root (Open view, drag in): it opens in an
  ordinary project (decided). All outside files from one folder project
  share one ordinary project, created the first time and reused after
  (decided); my call: it's found by remembering its name in the folder
  project's session entry, and recreated if it was closed.
- My call: opening a file inside some folder project's root, from
  anywhere, joins that folder project and switches to it (like today's
  "open in another project switches to it"). Nested roots: the deepest
  root wins. Files already open elsewhere when a folder project is
  created stay where they are; a restored session keeps each file in
  the project it was saved in.
- My call: an Untitled doc in a folder project saved outside the root
  moves to the project an outside file would go to.
- My call: an open file never loses its row. Deleted outside, hidden
  by a tick or the extension list, its row stays (dimmed) while it's
  open and goes when it closes; deleted outside it also shows unsaved.
  The checker and the filters skip rows of open files.
- My call: the root folder itself disappearing → the tree shows empty;
  open files behave as above. The project stays until closed.
- Filter bar (decided): searches the whole folder in the background,
  like the Open view's disk search (`FileSearch`), shown as a flat list
  of matches; my call: it follows the two visibility ticks, and a click
  opens the file like in the tree.
- Unsaved list, and dragging Unsaved onto a folder to save
  there work as in ordinary projects (my call).
- My call: the other projects' Open files tree is unchanged until
  piece 3.

**Session** (`user://session.json`, my call): a folder project adds
`root`, `show_hidden`, `hide_extensions`, `hidden_extensions` to its
saved entry; its open files and collapsed folders are saved as today.
Old sessions without `root` load as ordinary projects.

Check: a headless `folder_project_check.gd` (back up
`user://session.json` first): create on a temp folder, hidden / extension
filtering, a file created / deleted on disk shows up after a check,
open icon on / off, outside file goes to a new project.

## Non-goals

- Creating, renaming, moving or deleting files from the tree.
- Watching for content changes of open files.
- Swapping the existing trees (pieces 3 and 4) as part of this work.

## Anti-goals

- Rows below a folder jumping instead of sliding.
- The folder tree opening files the user didn't click.
- A big folder freezing the app (keep the checker to expanded folders).

## Left to the builder

Node structure inside AnimatedTree, how the checker diffs listings,
the exact glyph for "open", signal names, how to share the folder-pick
mode with the File explorer.
