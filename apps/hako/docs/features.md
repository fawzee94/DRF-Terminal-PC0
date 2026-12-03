# Features

## Box drawing over text blocks
Draws coloured rectangles around regions of code (fold blocks, comment blocks,
`#region`/`#endregion` pragma blocks) so you can visually see how code separates
and nests while reading. Purely visual, no editing behaviour.

Indent, brace and pragma boxes start on the line under the one that
folds the region (the header) and hold everything down to the last
line, closing `}` / region end included. Their left edge is the
leftmost of those lines (an indent box sits at the body's indent, a
brace box whose `}` is back at the header's column stays there), width
from those lines only. A folded or one-line region's box holds the
line itself, except pragma: a folded `#region` draws no box
(`RegionKind.boxes_when_folded`), and the caret on it lights the box
around it. Comment boxes hold their first line too
(`RegionKind.boxes_first_line`). A kind whose stylebox has `box_header`
meta on (Boxes setting "Include header") holds its header line too,
left edge at the header's indent. Shared by both consumers; the Godot
plugin's built-in boxes all include the header.

Boxes sit where CodeEdit draws the text, with wrap on or off, folded
blocks and scrolling (`get_scroll_pos_for_line`). Each box starts 4px
left of its text, and an outer box reaches 6px further right per level
of boxes inside it, so nested boxes don't share a right edge. No box
passes the text edge (minimap, or the scrollbar when the minimap is
off); a box holding a long or wrapped line reaches it. Wrap on: 6px
further in per box around it. Wrap off: nested boxes share that edge (a
step in would cut through text). Boxes
ending on the same line still share a bottom edge. Check after touching
the renderer: `godot --headless --path . --script
res://addons/bocks/box_position_check.gd`.

When boxes are worked out:
- A document is parsed only while shown; a hidden one waits until you
  switch to it. Parse requests in one frame run once.
- Typing and line edits reparse 80ms after typing pauses. Folding and
  unfolding reparse at once, in any file length: CodeEdit has no fold
  signal, so the parser checks on every editor redraw, reading the
  folded lines only when the visible line count changed. Resizing never
  reparses.
- Boxes follow every editor layout change, no scroll needed: resize,
  first show, minimap, gutters, font size, wrap, folding. On each editor
  redraw the renderer compares a snapshot (size, scrollbar, minimap,
  gutters, line height, char width, wrap, visible lines) with the last
  one; changed → widths measured again and boxes redrawn. A caret blink
  changes nothing, so boxes don't redraw. The layout itself is read when
  the boxes draw: on `resized` CodeEdit hasn't placed its scrollbar yet.
  Check: `addons/bocks/box_resize_check.gd`.
- Folding while scrolled to the very bottom keeps text and boxes lined
  up: Godot clamps the scrollbar but keeps drawing from the old top line
  (text past the end), so after a layout change the renderer re-sets
  the scroll to itself when the two disagree. Both consumers.
- The parser keeps each line's data between parses and reads again only
  edited lines, plus lines below whose comment / string state changed.
  Settings, syntax changes and opening a file read every line.
- Regions come sorted by first line. A redraw works out only the boxes
  on screen.
- A box keeps its `Region` object across edits (typing inside or above
  it); editing its header line makes a new one.

Rough cost at 5000 lines: typing parse ~36 ms, full read ~84 ms, redraw
0.3-1.6 ms. Checks after touching the parser: `parse_trigger_check`,
`line_cache_check` (300 random edits vs a fresh read).

Two consumers, same underlying logic:
- **Godot editor plugin** (`addons/bocks`) — attaches to every open tab in
  Godot's built-in script editor. Working.
- **Standalone text editor: Hako** (`standalone/`; `config/name`, so the
  window title and `user://` = `~/.local/share/godot/app_userdata/Hako/`;
  icon `standalone/hako.svg`, `config/icon`: two stacked blocks, red and
  blue outlines with text lines, on a dark rounded tile) — a Godot-made app with
  multi-document support, box drawing working on initial document open,
  no typing required first. Paths on the command line open after the
  session (`textblocks notes.md ~/notes`; from the source
  `godot --path … -- notes.md`; relative ones against the shell's `PWD`,
  `CommandLine`), through the Open path, the last one active. A file
  not made yet opens empty and its first save makes it, and any missing
  folders with a "Created folders" message (`FileOps.missing_folders`);
  a folder opens as a folder project, or switches to the one with that
  root. Check: `command_line_check`.
  One window: a second launch hands its paths (or none: "come forward")
  to the running app and quits; the running one opens them and asks for
  focus (Wayland may only show an attention hint). `SingleInstance`:
  a pid lock `user://running.pid` (alive = `/proc/<pid>`, Linux only)
  and an inbox `user://inbox/` polled every 0.5 s, requests oldest
  first; a handover nobody takes in 2 s means a stale lock, the launch
  starts after all. Real windows only (headless checks build editors
  too). Until a launcher wrapper checks first, the second launch may
  flash a window. Checks: `single_instance_check`, `one_window_check`. Sidebar shows open files as a tree nested by
  folder (common parent as root, compact folders) plus an Unsaved section
  for Untitled docs. A document whose text differs from disk (or an
  Untitled doc with any text) shows in Peach (`Documents/colors/unsaved`)
  in the tree, the Unsaved list and the header name; saving, reloading
  or undoing back to the saved text turns it back. Middle-click a file
  to close it, a folder to close
  every file under it (one Save dialog per unsaved file, Cancel stops).
  Right-click: a menu with Close (the selected files and every file
  under a selected folder).
  Collapsed folders are remembered in `user://layout.cfg` (`[open_files]
  collapsed`), across rebuilds, filtering and restarts; switching to a
  file expands its folders. At quit, folders with no open file left are
  forgotten.
  Drag an Unsaved entry onto a tree folder (or a file: its folder) to
  save it there: the item under the mouse is outlined in the accent
  colour during the drag, then a small "Save in <folder>" dialog asks
  for a name (empty, focused). Save is disabled with a dim reason for
  an empty name, a `/`, or a name already taken in that folder; Enter
  saves, Esc cancels. Only folders of the project's open files are
  targets; a project with only Untitled docs still uses Ctrl+S.
  Projects group the open files. The project bar shows one outlined
  button per project (`ProjectButton`) with its name, up to 120px then
  cut with "…" (full name in the tooltip); the active one is
  highlighted (`ButtonGroup`: clicking it again keeps it). A switch
  only moves the highlight; the buttons are rebuilt when the list of
  names changes (add, close, rename), so a clicked one lives to squish.
  The tree and Unsaved list show only the active project.
  [+] adds an empty project, shown as a dim "Untitled"
  (`UntitledProjectButton`) until its first real file names it after
  that file's folder; the name never changes on its own after that.
  Click switches (the project's last file comes back), double-click
  renames (Enter / Esc), middle-click closes the project and its files
  (save prompt per unsaved file, Cancel stops). Right-click opens a
  menu with the same Rename and Close project. Closing the last one
  leaves an empty project. New files and Untitled docs join the active
  project; opening a file open in another project switches to it.
  Folder projects: right-click the new-project button → "New project"
  or "New project+". "New project+" turns the Open view into "Choose
  folder" (folders only, no search); double-click / Enter on a folder
  makes a project named after it, its button showing a folder glyph
  before the name and the folder as its tooltip (renamable; the name never follows the
  folder). Its panel (`FolderPanel`, an `AnimatedTree`) shows the whole
  folder instead of the open files tree: folders first, natural order,
  each listed the first time it opens. Nothing opens on its own: a
  click opens a file, Ctrl / Shift-click only select, double-click /
  Enter open the selection; middle-click closes a file, or the open
  files under a folder. Open files get a `\uf444` icon, unsaved ones
  the unsaved colour; an open file always keeps its row (shown though
  the ticks hide it; dimmed when deleted outside).
  Right-click a row: Cut, Copy, Paste, Duplicate | Rename…, Set
  extension… | Close, Delete…. It acts on the whole selection when the
  row is selected, else selects just that row first. Greyed
  (`FolderPanel.menu_state`): the root takes only Paste / Close; Rename
  needs one row; Set extension a file; Close an open file under the
  selection; Paste something copied. The clipboard is in-app; cut rows
  are dimmed until a paste or another cut / copy. Paste lands in the
  clicked folder (or the clicked file's folder); a cut moves once, a
  copy pastes again. Clashes get copy names (`notes copy.md`, `notes
  copy 2.md`); Duplicate copies next to each item; a folder never goes
  into itself. Rename / Set extension are small name dialogs (the
  "Save in" one, `_ask_name`): Rename selects the stem, Set extension
  starts on the shared extension (dot optional, empty drops it, folders
  skipped); both greyed with a dim reason on a clash. Delete always
  asks, lists the items and names unsaved open files, then closes their
  tabs and moves to the system trash (`OS.move_to_trash`). Moves (cut,
  rename, extension) carry open tabs along (`DocumentManager.move_path`:
  text, undo, unsaved state, syntax for the new extension; no tab
  switch). Failures show one "Couldn't …" notice. Keys while the panel
  has focus (code keeps its own Ctrl+C): Ctrl+X / C / V, Ctrl+D
  Duplicate, F2 Rename, Delete; exact match, greyed like the menu;
  Paste lands in the last selected row (its folder for a file), or the
  root with nothing selected. Rebindable (Keybinds "Cut file"…); the
  menu shows the current keys (`KeybindSettings.shortcut_for`). The panel re-syncs
  at once (`Sidebar.refresh_folder`). Disk work in `FileOps` (copy
  names, paste plan, folder copy, move, trash).
  Right-click the
  project button for "Show hidden files" (dot-names, default off),
  "Hide extensions" (default on) and "Hidden extensions…" (a one-line
  dialog, e.g. `.uid .import`); all three per project. Every 1 s
  (`FolderPanel.CHECK_SECONDS`) the root and open folders are compared
  with the disk: new files / folders slide in at their place, deleted
  ones slide out, unchanged rows stay; a folder reopened is brought up
  to date at once; a missing root empties the tree. The filter bar
  searches the whole folder in the background (`FileSearch` with a
  root and the ticks), a flat list; click or Enter opens. A file inside
  a folder project's root joins it from anywhere (deepest root wins);
  a file from outside joins that folder project's one shared ordinary
  project (`outside_of`), made again if closed; an Untitled saved
  outside moves there. The session keeps the root, ticks, extension
  list and open folders; files reopen in the project they were saved
  in. Unsaved list and dropping Unsaved docs onto folders work as in
  ordinary projects. Checks: `project_list_check`,
  `folder_project_check`, `folder_panel_check`, `folder_sidebar_check`,
  `file_ops_check`, `move_document_check`, `file_menu_check`,
  `file_actions_check`.
  Session (`user://session.json`): projects (name, files, active file)
  and the current one; a session from before projects becomes one
  project named after its files' common folder. Per file: open files, the active one, and each
  file's scroll, caret and code folds, saved on open / close / save /
  switch and on quit; a file gets them back when first shown. Folds
  carry the file's modified time: changed outside the app → folds
  dropped (caret and scroll kept). A file with unsaved edits saves no
  folds ("Don't Save" at quit loses them). Reload, tabs/spaces toggle
  and auto-indent keep scroll, caret and folds too (`DocumentView`;
  same line numbers, clamped).
  Child folds are remembered under a folded parent (`FoldMemory`, one
  per document; Godot forgets them): unfolding the parent folds them
  again, innermost first, and the session saves and restores them. A
  child holding the caret stays open and is forgotten; a line that
  can't fold any more is dropped; lines added or removed above move the
  memory. Check: `standalone/fold_memory_check.gd`.
  Open swaps the sidebar to a file picker: a search bar, a row with a
  `~` / `/` toggle (home or the whole disk; starts at home, `/` when
  there's no home) and a "Hidden" tick (dot-files / folders, off by
  default), both remembered in `user://layout.cfg` `[open_view]`
  (changing one re-lists and reveals the active file again), then the
  disk tree (`FileExplorer`, an `AnimatedTree`, each folder read the
  first time it opens; folders first, natural order, broken symlinks
  and unreadable folders' contents left out). A big folder shows 300
  entries (`PAGE_SIZE`), then a hint row (⋯, small dim text) "18,622
  more — click to load, or use the search": a click or Enter slides
  the next 300 in. Revealing a file past the shown entries opens the
  folder on that file's page instead (nothing above it is loaded), with
  a hint row on top "600 earlier — click to load" that slides the page
  above in. The threaded whole-disk name search (hidden files included)
  replaces the tree while there's text. In the tree and the search
  results a click selects (a folder also expands/collapses),
  double-click or Enter opens; Enter in the search bar opens the first
  result. In the tree Ctrl/Shift-click selects several files, opened
  together. A file with a NUL byte in its first 8 KB asks "doesn't look
  like a text file. Open anyway?" first (already-open files and session
  restore skip it).
  Every sidebar view has a header, then a 1px Border-colored divider.
  Documents view header: the current file, bold uppercase extension
  (10px; the dimmed file glyph when there's none, e.g. `rofi_commands`,
  `.bashrc`, Untitled), a Border-colored `•`, then the name without
  extension at section title size. Extension, dot and name share the
  same vertical middle (measured from the glyphs, so it holds for any
  font or size). Clicking it opens / closes a file info panel
  (remembered in `user://layout.cfg`; the height grows / shrinks while
  the rows fade, 0.45 s ease-out, reversible mid-way, none at startup): folder (home as `~`, full path
  in the tooltip), last modified, Ln / total lines, Col and selection
  length (only while something is selected, with its word count:
  `Sel 25 · 4 words`), then file size and word count at 10px
  (`1,204 words`; a word is anything between whitespace; counted 80 ms
  after typing pauses, `WORDS_DELAY_SECONDS`).
  Each fact has an accent Nerd Font icon, icons share one column width.
  Long facts trim with "…" instead of widening the sidebar (Col stays
  unstretched so the selection sits beside it).
  Caret facts update live; modified and size on switch and save /
  reload. Untitled shows "Unsaved", no modified line, and the size of
  its text. 4px between the name and the panel and between its lines;
  closed, the header keeps the other views' header height. Under the divider, a half-height toolbar (new project, new, open,
  save, print, close, outline show / hide; 10px glyphs), a second divider, the project bar, the
  tree, the Unsaved list, and a filter bar at the bottom (the Outline has
  its own panel under this one, below). The filter keeps documents whose full path contains the text
  (any case; Unsaved list by name); Enter opens the first match, Esc
  clears. Print (the toolbar button or Ctrl+P): Godot can't print, so
  the active document is written to `user://print/<name>.html`
  (`PrintPage`): white by default, every colour (text, syntax, line
  numbers) darkened to at most 45 % lightness with its hue kept, so the
  theme's light colours read on paper; the General tick "Dark print
  page" (`print_dark`, default off) keeps the app's dark look instead.
  Code font, size and tab width as in the editor; colours kept in print
  / PDF; and opened in the browser, which opens its print dialog on load:
  preview, printer, Save as PDF. Folded lines print open; boxes aren't
  printed. Ctrl+S
  saves the current document like the save button (Save As for
  Untitled, its dialog starting at home). Right-click the save button:
  Save / Save as… (each with its keys); Save as (Ctrl+Shift+S) opens
  Godot's FileDialog in the file's folder with its name filled in, writes
  the new file and the tab follows it (the old file stays on disk, out of
  the list; a folder project hands it to the project owning its folder).
  The same path just saves; Untitled is a plain Save. Saving (Save as
  or an Untitled's Save) onto a file open in another tab replaces that
  tab: it closes and the saved one takes its place, focused. With
  unsaved edits there, "Overwrite them?" asks first; Cancel keeps all
  (while closing, the document stays open).
  Files that aren't UTF-8: read through `TextEncoding` (the bytes after
  a BOM must equal the read text's UTF-8 bytes; CRLF passes). Such a file
  opens normally, editable, with a Peach `\U0F0026` right after the name
  in the header and in the info strip (tooltip "Not UTF-8: saving replaces N characters with
  �") and the same sentence as an info panel row (`WarningIcon` /
  `WarningLabel`, 12, wraps). Saving it in place asks first ("Save
  anyway" / Cancel): Ctrl+S, the button, Save as onto the same path, the
  close prompt's Save (Cancel keeps the tab). Save as to a new path
  doesn't ask. After a save it's UTF-8: mark and row go; reload checks
  again. A UTF-8 BOM is kept on save and Save as. A failed save keeps
  the tab and its edits (Save as writes before closing the old tab).
  Check: `text_encoding_check`.
  Templates: Save's menu has "Save as template…": a name dialog (the
  file name in, stem selected; Untitled empty; no "/", no leading dot);
  an existing name asks "Replace it?". A template is a plain file in
  `user://templates/` (`Templates`, folder handed in), named with its
  extension. Right-click the new button: "New document" (its keys), the
  templates (natural order, read each time the menu opens), "Delete
  template ▸" (asked, to the trash), "Open templates folder"; none yet:
  a greyed "No templates yet" and Delete greyed. A template opens as
  `Untitled-N.ext` (`DocumentManager.new_document(text, extension)`):
  highlighted for its extension, unsaved, no undo, no boxes. Saving an
  Untitled suggests its name. Plain copies: no placeholders.
  Other views (Open, Settings, Find & Replace) header: ← back (same as
  Esc), the view's glyph and title. Both headers have the same height,
  so switching views doesn't shift the content.
  Every scroller (code editor, documents tree, Unsaved list, file
  browser tree, search results, Settings) fades its top / bottom 24px
  into the background behind it while there's more to scroll that way.
  That fade is the only cue: scrollbars are hidden app-wide (theme, no
  width; wheel / keys still scroll), except the code editor's own
  (`CodeVScrollBar` follows the "draw scrollbar" setting,
  `CodeHScrollBar` always shown). A fade is top_level, so it takes the
  alpha its scroll area is drawn at (fades out with its panel).
  The sidebar's boxes fade into the app background toward the code
  (`SideFade`: 200px, squared, drawn in 8 bands under the boxes'
  contents; the collapsed toolbar too); the corners on that side are
  square, only the window side's outer corners are round (per-side
  theme variations, e.g. `SidebarPanelTopLeft`). The lists' top / bottom
  fades in the sidebar follow the side fade (`EdgeFade.follow_side_fade`).
  Checks: `side_fade_check`, `sidebar_corners_check`.
  Settings (gear in the ToolsBar) swaps the sidebar to a search box, a
  list of pages (General, Boxes, Theme, Syntax, Keybinds: glyph + name,
  `SettingsPageButton`, no background / border, lift + squish) and, at
  the bottom, the Tools page's row (glyph + "Tools", same look) as a
  heading over a row of icon buttons (names as tooltips). The Tools page
  lists each tool in full (glyph + name, following the tabs / spaces
  glyph), built from the icons: a row runs and pins the same tool. A page row fades through to its page (`ViewSwap`, forward;
  the tools row fades out with the list); the header shows ← and the
  page's glyph + name. ← or Esc on a page fades back to the list; Esc on
  the list or the gear (anywhere) closes Settings. Settings reopens on
  the page last shown (this run only). The pages keep 6px off the
  scrollbar. `SettingsView` builds the list from each page's `Pinnable`.
  Opening / closing anything foldable in the sidebar animates the same
  way (`Reveal`: the height grows / shrinks while the content fades,
  0.45 s ease-out, reversible mid-way): Syntax languages, the file info
  panel.
  Anything clickable answers the pointer (`PointerFeel`, one object per
  control; text stays sharp while scaled, every font being drawn from a
  distance field, MSDF). Hovered it lifts: a lighter shade (115 %) and ~4px bigger,
  at most 105 % (`hover_scale`), 0.1 s in / 0.15 s out; buttons keep
  their theme background / outline hover underneath; disabled ones
  don't lift. Pressed it squishes and springs back, 0.15 s: ~8px
  narrower, at least 85 % (`press_scale`: icons 85 %, bottom bar ~85 %,
  a 300px page row 97 %); not checkboxes / toggles (they still
  lift). Hover and press multiply into one scale (pressed while
  hovered: squishes from the lifted size, back to lifted). One hook,
  `PointerFeel.watch(self)` in the editor's `_ready`: every
  `BaseButton` there and added later (once, even when moved: the
  sidebar is reparented on collapse). Hiding a hovered button ends its
  lift (Godot sends `mouse_exited`). The Syntax language header
  squishes its whole strip when its fold button is pressed (that button
  has the `no_squish` meta, it still lifts). The file name is clickable
  text: `attach_text` lifts it (no background), its `clicked` squishes
  it. No pointing-hand cursor anywhere: the cue comes from the app.
  Tree / list rows keep their theme row tint (a row can't lift).
  Switching view (Documents, Open, Settings, Find & Replace) fades
  through with a nudge (`ViewSwap`): the old header + view fade out
  drifting 12px back, the new ones fade in from 12px ahead (into a view
  right to left, back to Documents the reverse), 0.12 s out + 0.18 s
  in. The fading-out view takes no clicks or Esc; a switch mid-way
  finishes the current one at once. The sidebar keeps the shown view in
  `_shown_view` (the views' `visible` lags while they fade).
  A new active document (switch, open, close) swaps the file header
  (name + info panel) the same way, always forward (a second
  `ViewSwap`, `_file_swap`). Its name, rows and live caret / size
  tracking switch at the swap point, to the newest active document
  (fast switches land on the last one); a sidebar refresh mid-swap
  neither cuts it nor shows the new values early. Off screen (another
  view) or while a view swap fades the header: updated at once.
  `set_active_editor` only stores the editor; `reveal()` hands it on.
  The Open files tree is an `AnimatedTree` (`OpenFilesTree` builds its
  rows with `layout()`, then only adds / removes what differs): folders
  slide open / closed; opening a file slides its row in, closing slides
  it out (a folder left empty goes with it, a compact folder that
  splits / merges slides too); a file opened inside a collapsed folder
  is added quietly. The filter, a project switch, startup and a new
  common parent change the tree at once. Folder rows can be selected;
  unsaved files use `UnsavedTreeRowLabel`. Check:
  `standalone/open_files_tree_check.gd`.
  `AnimatedTree` (every tree: Open files, folder projects, the Open
  view): a tree of real rows
  (`TreeRow`, a flat button, so rows lift / squish). A folder's children
  sit in a `Reveal`, so they slide open / closed and the rows below
  follow; adding / removing a row slides it too (a closed folder takes
  rows at once; 300 rows take ~0.19 s headless, the check allows
  0.2 s, best of 3 runs). Rows are keyed by a path the owner picks. Each row: indent,
  arrow, a column 4 letters wide (left-aligned) and the name, like the
  file header: a file's bold capital extension (10px, `TreeRowExt`)
  and its name without it (`GD main`, `GZ a.tar`); no extension, or a
  dot-file with no second dot (`.bashrc`): the dim file glyph and the whole name; an extension over 4 letters:
  3 and `…` (`JSO…` for `.jsonc`), the full name on hover; a folder:
  its folder / open-folder glyph. An optional icon follows the name
  (`set_row_icon`); `set_row_label_style` gives the name another theme
  look; `set_row_hint` makes a note row (⋯, small dim text). Plain click selects (a file also
  `row_clicked`, a folder toggles), Ctrl adds / removes, Shift selects
  the range from the last clicked row, double-click or Enter
  `rows_activated` (files only), middle-click `row_middle_clicked`,
  right-click `row_right_clicked` (with the screen position; a row
  outside the selection becomes the selection first).
  Keys: Up / Down through the visible rows, Right opens / steps in,
  Left closes / steps out. `folder_opening` lets the owner fill a
  folder the first time; `reveal(path)` opens its folders, selects and
  scrolls to it; a handed-in `can_drop` makes rows drop targets
  (outlined in the drop colour, `dropped`). Check:
  `standalone/animated_tree_check.gd`.
  The search box (`SettingsFilter`) searches every page and the tools:
  typing swaps the list / page at once for one flat list, a line per
  matching row (`setting_row` group, matched on all its text), its name
  (pin label, button text or first label) with its page dimmed beside
  it. A page whose name matches comes first (glyph + name), then all its
  settings. A setting result fades to its page, scrolls the setting to
  the top and lights it up (160 % shade) until the next click anywhere,
  then it fades back (0.3 s); leaving the page, a new search or closing
  Settings ends it too; a page
  result opens the page at the top; a tool result runs the tool and
  brings back what was shown. Esc clears first (back to the list or
  page), closing Settings clears too. Syntax languages and per-extension
  box ticks aren't rows (not found).
  - General: code editor options, applied live to every open document
    and saved to `user://general.cfg`. Ticks: scrollbar, minimap, line
    numbers, fold gutter, show spaces, show tabs, wrap text, match
    brackets, middle mouse paste, line guide, indent with spaces, auto reload (each
    pinnable; a pin flips the tick). The active document is checked
    against disk every second: auto reload on, a clean document reloads
    silently; off, it asks Reload / Keep mine (Keep mine marks it
    unsaved, no new prompt until the file changes again). A document
    with unsaved edits always asks Overwrite / Reload. Minimap width (20–300, default 50). Indent
    size (1–8, default 4): live on every document, existing text not
    rewritten. Indent with spaces (default off) only sets the style of
    new documents; opened files take the style of their first indented
    line, the default only if none. Line guide column (0–200, default 80):
    one vertical line at that column (Godot's `line_length_guidelines`),
    shown while the Line guide tick is on (default on) and the column
    isn't 0; the column is kept while hidden. Text colour, alpha from
    the Theme's Line guide alpha
    (`CodeEdit/colors/line_length_guideline_color`); 1px, Godot has no
    width setting. A marker only, wrap
    stays at the window edge. Region tags start / end (default `+` / `-`,
    applied on Enter or focus out, ignored while either is empty; they
    also drive the pragma boxes).
    Match brackets: with the caret on the outer edge of a `()`, `[]` or
    `{}` pair, both brackets get underlined (Godot's built-in).
  - Tools (the icon row under the page list, and its page): one-shot
    actions on the current document. Find & Replace,
    toggle tabs/spaces (converts the document's indentation),
    auto-indent, go to line, fold all, unfold all (also clears `FoldMemory`, so
    children hidden under a parent stay open) and strip trailing spaces
    (spaces and tabs at every line end, Markdown hard breaks too; one
    undo step, caret kept, no edit when there's nothing to strip).
    Go to line (Ctrl+G, rebindable) opens a popup at the top centre of
    the code (`GoToLinePopup`, owned by the editor): one field, its
    placeholder "Line 12 of 340 · line[:column]". "120" or "120:8"
    (1-based); a line past the end goes to the last; Enter jumps the
    caret there, centres it and closes; Esc or a click outside closes;
    focus goes back to the code. Not a number: warning style, Enter does
    nothing. No fade: a popup is its own window.
    The tools row wraps (`HFlowContainer`): more icons never widen the
    sidebar. Auto-indent puts comment lines at the level of the
    next code line (the last code line's level at end of file); text
    after the marker is left alone. Comments use the document's own
    markers (`#`, `//`, `/* */` incl. block middles), `#` when the
    document has none. Comment lines starting with `*` get one extra
    space so block stars line up.
  - Boxes: extension dropdown, a "Caret box" block, then one block per
    region kind. Caret box: the innermost box around the main caret
    (its first and last line included) fades in to the caret look in
    0.2 s and fades out in 0.35 s (ease-out); moving to another box
    crossfades. Fill row: the fill it fades to (theme colour
    `Boxes/caret_fill`, white). Fill alpha row (0.0–100.0 %, 0.1 steps,
    default 4 % from the theme). Border alpha row (0-100%, whole percents,
    default 80%): its border keeps its colour (syntax colours too) and
    fades to this alpha; set on the theme in memory, saved in
    `user://box_styles.cfg`. The Godot plugin fades the same, with the
    same white and 80% built in. The
    block's title is a tick for whether that kind draws boxes in the
    chosen extension (saved to `user://region_kinds.cfg` on every
    tick; tooltip names the extension). Under it, Border, Border alpha,
    Border from syntax, Fill, Fill alpha and Corners, each with a reset,
    for every file (saved to `user://box_styles.cfg`, shown live).
    Alphas are percent in 0.1 steps (fills default 0.8 %), defaults from
    `theme.tres`; a colour pick keeps the alpha set. Corners scales every corner by its ratio to the top-left
    one (a double corner, like brace's bottom-right, stays double).
    "Border from syntax" (off by default) gives each box the syntax
    colour of its first line's first word instead, Border alpha kept,
    and greys out Border; a plain word keeps the Border colour.
    "Include header" (off by default, not on the comment block) makes
    the kind's boxes hold their header line too.
    Small "Reset to defaults" at the bottom resets the styles and the
    caret box only.
    Untitled docs draw no boxes.
  - Theme: named values (text, accent, background, panel, border
    colors; line guide alpha, 0–100 %, default 10, kept when Text
    changes; outer/inner corners; text, small text and code size; app
    font and code font), each with a reset, plus Reset all. Font rows
    (`FontPicker`, installed fonts read once per run):
    Default (the shipped DepartureMono Nerd), Browse… (native file
    chooser, .ttf/.otf/.woff/.woff2) or any installed font. App and
    code font are independent. Applied live, saved in
    `user://theme.cfg` on top of `theme.tres`. A glyph missing from the
    chosen font falls back to DepartureMono Nerd, then the bundled GNU
    Unifont and Unifont Upper (pixel style, nearly all of Unicode). No
    system font search: it's per glyph and made files full of rare
    symbols take seconds to open. Set in the fonts' `.import` files
    (`allow_system_fallback=false`, `fallbacks`) and in `FontChoice.make()`.
    Zoom changes Code size by 1 (8–40): Ctrl + `+` / `=` / keypad +,
    Ctrl + `-` / keypad -, Ctrl + wheel over the code editor; Ctrl + 0
    resets to `theme.tres`. Input actions `zoom_in`, `zoom_out`,
    `zoom_reset`.
  - Syntax: one foldable language per list of extensions (`gd, sh,
    bashrc`; a file's extension is the text after its last dot, so
    `.bashrc` → `bashrc`, `Makefile` → none). A lone `.` stands for
    files with no extension (`Makefile`, `test2`, `Untitled-3`;
    `SyntaxSettings.NO_EXTENSION`), so they can have a language too;
    the field keeps it, the placeholder says so. Check:
    `syntax_no_extension_check`. Header: fold arrow, the
    extensions as a bold editable field on a lighter strip, delete. A
    language's body is built the first time it opens and slides open /
    shut after that, the panel isn't rebuilt.
    Inside: Font (top row, same dropdown as Theme's font rows,
    `FontPicker`; Default = the Theme code font, which files with no
    language also use; size and zoom stay global), Comments (line comment, optional block start / end, one
    colour; also what boxes use to find comments), Strings (`"` and `'`
    checkboxes, one colour), keyword groups (swatch, name, delete, then
    a wrapping comma list drawn in the group's colour; Enter counts as a
    comma, case-sensitive), "+ Add group". "+ Add language" (opens
    unfolded with the field focused), small "Reset to defaults" bottom
    right. Languages start folded. First language wins an extension and
    first group wins a keyword; the later field turns Peach
    (`WarningLineEdit` / `WarningTextEdit`) with a dim "already used by"
    note. A keyword that isn't a plain word (letters, digits, `_`, e.g.
    `@export`) can never match Godot's `CodeHighlighter`: its box turns
    Peach with a "never matches" note. Numbers, symbols, functions and members keep the theme's
    `Syntax` colours. Defaults: gd, json / nix, C-like. Saved in
    `user://syntax.cfg` (`SyntaxSettings`), applied live to open files
    (`DocumentManager.apply_syntax()`), boxes re-parsed.
  - Keybinds: one row per action (New Ctrl+N, Open Ctrl+O, Save Ctrl+S, Save as Ctrl+Shift+S,
    Cut / Copy / Paste / Duplicate file Ctrl+X / C / V / D, Rename
    file F2, Delete file Delete (folder panel focused),
    Close Ctrl+W, Next / Previous project Ctrl+Tab / Ctrl+Shift+Tab
    (wrap around), Find & Replace Ctrl+F, Go to line Ctrl+G, Print Ctrl+P, Zoom in / out / reset, Tabs /
    spaces, Auto-indent, Fold all, Unfold all and Strip trailing spaces
    unbound, Settings Ctrl+, Fullscreen F11) with a key button (`KeyButton` field style) and a reset.
    Click the key, press a combo: it replaces all the action's keys.
    Pressing one of the default keys, or reset, brings all defaults
    back (e.g. zoom in's three). Esc cancels, bare modifiers are
    ignored. A key already used by any action (built-in `ui_*` too) is
    refused with a dim "X is used by Y" line; no key shows "Unbound".
    Shortcuts do what their button does (Open and Settings toggle the
    view), handled in `Sidebar._input` before the code editor, with
    exact modifiers (Ctrl+Shift+N is not Ctrl+N). Keys with a numpad
    twin (0–9, `+ - * / .`, Enter) also work from the numpad (Ctrl+numpad
    0 resets zoom); the twin is hidden in the row, and a numpad key
    pressed while rebinding stores the main key. Saved in
    `user://keybinds.cfg`, applied at startup.
  ToolsBar = pinned shortcuts + the gear (always last). Right-click a
  page row, a setting or a tool → "Pin to toolbar"; right-click a pin →
  "Unpin". Drag pins to reorder. A pinned setting or tool runs its
  action, a pinned page opens Settings on that page; clicked again while
  that page is shown, it closes Settings (the Tools page too). Saved
  pins with no item any more are skipped.
  Pins saved in `user://toolbar.cfg`; first launch pins tabs/spaces and
  auto-indent. Extra pins wrap to a second row (`HFlowContainer`).
  The bar is 30px tall: its own theme variations `ToolsPanel` (4px
  top / bottom padding) and `ToolsBarButton` (none top / bottom),
  icons at the normal size; pin buttons get the variation in
  `PinBar._make_button`. Its buttons lift and squish like every button (~85 %
  at their width).
  Find & Replace (Ctrl+F, the Tools button or its pin) swaps the
  sidebar to a find view for the active document: find and replace
  fields, ↑ ↓ (Shift+Enter / Enter) with a match counter between them
  ("2 / 3", "– / 3" when the caret isn't on a match, "0 / 0"), Match
  case, Whole word, Replace, Replace all (one undo step). The counter
  follows typing, jumps and edits in the document. Matches highlight live in the accent
  color. Ctrl+F while open refocuses the find field, Esc closes it.
  Sidebar and editor sit in an `HSplitContainer`: drag the gap to resize
  (min 200px). Width is remembered in `user://layout.cfg`.
  Collapse button (first in the toolbar, a bars icon either way: no
  arrow, so it fits either side) or Ctrl+B collapses the
  sidebar to its toolbar, floating bottom-left (top-left with Toolbar on
  top) over the editor at the
  sidebar's width; the editor takes the full width with an 8px left
  gap, and its gap on the bar's side (bottom, or top) grows from 8px to
  the bar's height with its margins, so the bar never covers code. It
  follows the bar when it wraps to a second row.
  In that freed band, right next to the bar on its row, the info strip
  (`InfoStrip`, owned by the editor): the file name in the header's
  style (`CurrentFileLabel`, its own scene, shared) and the info
  panel's Ln / Col pairs, Sel only while selecting (`FileInfoPanel`
  `add_pair` / `caret_texts`). The name is never trimmed, sits centred
  on the row at 16 (`InfoStripName`, fixed: no size setting moves it);
  the extension as in the header; Ln / Col / words / Sel tiny (the
  panel's `TinyIcon` / `TinyLabel`, 10). Words and Sel's selection words
  as in the panel (counted after the same typing pause; `caret_texts`
  builds Sel for both). Ln / Col / Sel start hidden: clicking the name
  (it lifts and squishes like the header's) fades them in / out (the
  strip fade); its own state, saved in `layout.cfg` (`[info_strip]
  open`, default off), apart from the info panel's. Shown, spacers
  spread the groups over the row, re-spacing on resize and when Sel
  shows / hides. The strip ends 8px before the active document's
  minimap (the code's edge with the minimap off), following resizes,
  switches and minimap changes.
  Live with the caret; a new document fades
  it through (`ViewSwap`, forward); unsaved colours the name. It fades
  in (0.15 s) when a collapse settles and out as an expand starts; with
  the sidebar on the right it ends next to the bar. A
  window too narrow for the whole name lets the strip run past its band. Opening a view (Settings, Find, Open, a pinned page) expands
  it first, and collapsed a view button only opens: it comes back on
  what was clicked, even if that view was the last one shown. The
  collapse button / Ctrl+B brings back whatever was last shown. Collapsed state saved in `layout.cfg` (`[sidebar] collapsed`).
  Collapse and expand slide (0.5 s, ease-in-out sine, `SIDEBAR_SLIDE_SECONDS`):
  the editor's edge glides between the sidebar's edge and the 8px
  window gap (and its bar-side gap grows / shrinks) while the panel fades, its scroll edge fades with it; the
  sidebar floats at full height meanwhile. Ctrl+B mid-way reverses from
  where it is. Startup restores a collapsed sidebar without a slide.
  A newly shown document (switch, open, closing the active one, project
  switch) fades through like a view (`ViewSwap`, `_swap_document`,
  always forward, 0.12 s + 0.18 s): `DocumentManager` has already
  swapped them, so the old one is put back on screen to fade out. It
  loses focus at once: keys typed during the fade-out are dropped. The
  new one takes focus at the swap point only if the old one had it or
  nothing did (focus in the Open files tree stays there). A closed one
  is gone: only the fade-in. A switch mid-swap finishes it at once.
  Not at startup (`_started`, set at the end of `_ready`;
  `is_node_ready()` is already true inside it). An empty project hides
  documents at once.
  Startup: the splash has no logo; splash and window clear colour are
  the app background (#282828, `project.godot`). Then the whole app
  fades in (0.6 s ease-out sine, `APP_FADE_SECONDS`), two frames late so
  the slow first frames (restore, first parse) don't skip it. The splash
  colour is fixed: a Background changed in Settings doesn't reach it.
  "Sidebar on the right" (Settings → General, `general.cfg`
  `sidebar_right`) moves the sidebar, or the collapsed toolbar, to the
  right, live, keeping its width; nothing inside it is mirrored. The code
  always keeps an 8px gap from the window's left edge.
  "Toolbar on top" (Settings → General, `general.cfg` `toolbar_top`,
  default off, live) moves the ToolsBar above the file name. Collapsed,
  it floats in the top corner (left or right), the editor's top gap
  making room for it (see collapse above).
  Fullscreen (F11, rebindable) toggles borderless fullscreen
  (`WINDOW_MODE_FULLSCREEN`) and back; not remembered across restarts.

## Outline (standalone editor)

Its own panel under the sidebar's main panel (6px gap, square where they meet), a divider you
drag between them (offset saved in `user://layout.cfg` `[outline]
offset`; main ~60 %, outline ~40 % by default): the active document's
members as a tree. Shown only with the Documents view: on Open,
Settings or Find it fades out with the view swap and that view gets
the full height; collapsing the sidebar hides it (both panels fade
during the slide). The outline icon at the end of the Documents
toolbar (lit while shown) hides it for good: its contents fade, then
the empty panel shrinks away while the main panel grows into the
space; a second click is the reverse, back to its divider offset (only
borrowed while animating, the saved one is kept) (`[outline] visible`,
default on). Header: a dim "Outline" and an A→Z toggle
(`[outline] sorted`); a filter bar at the bottom. A kind glyph per
row, then the name as written. Inside each level: regions → signals → properties →
methods → containers (classes, objects, headings, sections), each in
file order; A→Z sorts inside each group and keeps groups and nesting.
Everything starts open.

Regions, in every file type: each region start line (Godot's own check,
so the tag sits right against the comment marker: `#+ Setup`,
`//+ Setup`; `# + Setup` is a plain comment) is a row named by what
follows the tag ("Region" when nothing), a bookmark glyph, nested
region in region; members inside a region stay in their own groups,
not under it. A row the language found on a region line (the fallback
reads Lua's `--+ Setup` as code, a section when indented lines follow)
is dropped, what's under it moves up.

Per language (by extension, built in, `Outline`):
- GDScript (`gd`): `signal`; `var` / `const` / `enum` (annotations and
  `static` before them allowed); `func`; `class` nests its members. A
  member counts only at its container's body indent, so locals inside a
  function aren't listed.
- QML (`qml`): objects (`Type {`, `Behavior on x {`) nest by braces
  (braces in strings and comments don't count), named `Type  id` when
  an `id:` sits directly in them; `signal`, `property` (with `default` /
  `readonly` / `required`), `function`, handlers (`onClicked:`,
  `Component.onCompleted:`) as methods. Grouped properties
  (`anchors { }`) are skipped.
- Python (`py`): `class` nests; `def` / `async def`; module- and
  class-level `NAME =` / `name: T =`.
- Markdown (`md`, `markdown`): headings, nested by level; fenced code
  skipped.
- Shell (`sh`, `bash`, `bashrc`): functions (`name()`, `function name`).
- cfg / ini (`cfg`, `ini`, `godot`, `tscn`, `tres`): `[section]` lines
  only (no keys).
- Anything else: by indentation, read from the text alone (folds and
  box settings don't change it): a line with more-indented lines under
  it is a row, holding the rows among them. Comment lines are skipped:
  starting with `#`, `//` or `;`, `--` on its own (`-- note`; `--flag`
  stays code), and everything from `/*` to `*/` (so a `* item` bullet
  list outside one is text and nests). A tab
  counts as the editor's indent size. A header that's only a bracket
  (`{`) takes the previous code line's text (comments and blank lines
  skipped) when it sits at the same depth (`foo()` over its `{`: one
  row); with nothing to name it after (JSON's outer `{`, objects in an
  array, a GNU-style `{` indented under its `if`) it gets no row and
  what's in it moves up a level.

Filter: keeps rows whose name holds the text (any case) with
everything under them, and the rows above them; Enter jumps to the
first match, Esc clears. The text stays when the document changes (not
saved). Every row filtered out → "No matches".

Click a row: the caret goes to the name (opening any fold hiding it),
the line is centred, the editor gets focus. On a class / object /
heading row only the arrow folds it; a click on the name jumps
(`AnimatedTree.toggle_on_arrow_only`). The outline rebuilds when the
document's parser has parsed (80 ms after typing pauses) and on a
document switch or close; while hidden it skips that and catches up
when shown. Rows are keyed by names, not lines, so typing
keeps them in place; new rows slide in, gone ones out; a reorder, a new
document or A→Z builds the list again. Nothing found (or no document):
"Nothing to outline" (it wraps, so it never holds the sidebar wide). Checks: `outline_check` (languages, keys, sort,
fallback, filter), `outline_pane_check` (rows, jump, fold, sort, filter,
empty), `outline_sidebar_check` (whole editor: panel, views, collapse,
toolbar, show / hide toggle; backs up and restores session.json and
layout.cfg itself).

## Region kinds detected today
Panel names in brackets. Each line gets one kind (first match wins), so a
line never opens two boxes.
- [indent] Fold/indent blocks (via Godot's own `CodeEdit` folding)
- [comment] Multi-line comment runs
- [pragma] `#region` / `#endregion` pragma markers
- [brace] Brace-matched blocks (`{ }`) for C-like languages and JSON — opens on a
  trailing `{`, closes via per-line brace-depth scanning (not limited to a
  lone `}` on its own line)

Folding (and so [indent] boxes) is Godot's: a line folds if the next
non-blank line is indented deeper, unless it sits inside a string or
comment. Files with no language set up (`.md`, `.conf`, Untitled) have
no string or comment markers, so they fold by indent only (a wrapped
task bullet folds, `##` headings don't).

## Idle CPU

Idle, Hako draws nothing (`low_processor_mode`: a frame only when
something changed) and has no audio thread (driver `Dummy`). The main
loop still turns while idle, sleeping a fixed time per turn (a key
doesn't wake it early): ~60 turns a second focused, ~10 in the
background (`StandaloneEditor`, on application focus in / out).
Measured on the dev build, one core: 20.5% before, 4.6% focused, 2.8%
in the background; an empty Godot project with the same settings idles
at 2.6%, so the rest is the engine and driver. Timers, caret blink and
`EdgeFade` polling measured as noise.

## Daily Hako: packaging (NixOS)

`flake.nix` builds the package: the system's Godot (same nixpkgs as
the system flake, nothing extra fetched or compiled) exports `hako.pck`
(export preset "Linux": no checks, docs or MCP plugin; the build drops
the MCP autoload from its copy of `project.godot`), and installs:
- `bin/hako`: the launcher (`packaging/hako.sh`). If Hako is already
  running (lock `~/.local/share/hako/running.pid`, alive in `/proc`),
  it hands its paths (made absolute) to the running app's inbox and
  ends before any window opens; else it runs
  `godot --main-pack hako.pck -- <paths>`.
- `share/applications/hako.desktop`: launcher entry, "Open with" for
  text files (registered, not the default).
- `share/icons/hicolor/scalable/apps/hako.svg`.

The pack carries the `hako_daily` feature, so the daily app keeps its
data in `~/.local/share/hako/`; runs from the source and the checks use
`~/.local/share/godot/app_userdata/Hako/`. The two never touch.

The system flake (`~/dotfiles/system_configs/flake.nix`) has the input
`hako` = `git+file:///home/fwz/Claude/textblocks?ref=refs/tags/v0.1`,
following its `nixpkgs-unstable`; `modules/packages.nix` lists it with
the text editors.

**How to update your daily Hako**
1. Commit what you want in it, then tag it:
   `git tag -a v0.2 -m "Hako 0.2"` (in `~/Claude/textblocks`).
2. Optional, to see it builds: `nix build .#` (the package is in
   `./result`; `./result/bin/hako` runs it, on your daily data).
3. In `~/dotfiles/system_configs/flake.nix`, change `v0.1` to `v0.2` in
   the `hako` url.
4. `sudo nixos-rebuild switch --flake /etc/nixos#DRF-terminal-PC0`
   (it updates `flake.lock`), then restart Hako. Commit the dotfiles.

When nixpkgs-unstable updates Godot, the next rebuild re-exports the
pack with the new Godot by itself (still nothing compiled).

## Theme (standalone editor)
All visuals live in `standalone/theme.tres`, the project theme
(`gui/theme/custom`). Edit it in Godot's Theme editor.
- Control types: font, sizes, text colors, panels, search bar, trees,
  lists, CodeEdit background. Variations `DimLabel`, `SmallButton`,
  `SmallLabel`, `InfoIcon` (accent, 14px), `TinyLabel` / `TinyIcon`
  (10px, file info size line), `BoxButton` (small button with a Border-colored fill,
  accent border on hover; find view buttons). Buttons are non-flat over an empty `normal` style, so
  hover / pressed show the rounded `inner_*` backgrounds.
- Trees and lists leave 6px between the highlight edge and the item's
  icon glyph / text (`Tree/inner_item_margin_left = 6`,
  `ItemList/h_separation = 12`).
- `Syntax`: number, symbol, function, member colours for every file;
  keyword, string, comment are only the starting colours of new
  languages / groups (each language keeps its own in `syntax.cfg`).
- `Boxes`: one `StyleBoxFlat` per region kind, named after it
  (`indent`, `brace`, `comment`, `pragma`), all with the same faint
  fill (colors, border, corner radius, padding as `expand_margin_left` /
  `expand_margin_right`). The nesting step is `NEST_STEP` in
  `box_renderer.gd`.
- Sidebar boxes (main panel, outline, toolbar) sit 6px apart, and only
  the sidebar's outer corners are round: the top of the first box shown,
  the bottom of the last; where boxes meet, square
  (`Sidebar._round_outer_corners` picks a variation `SidebarPanel` /
  `ToolsPanel` + `Top` / `Bottom` / `Square`, on every show / hide and
  Toolbar on top). Collapsed, the toolbar alone is round all round. The
  split's 6px is `VSplitContainer` `separation` in the theme (the
  outline toggle borrows it while animating). Corners that change round
  / square animate: the toolbar's corners facing the panels follow the
  collapse slide (`Sidebar.set_slide`), and with Toolbar on top the main
  panel's bottom corners follow the outline's shrink (a style copy on
  the node while it animates, `_morph_corners`). Checks:
  `sidebar_corners_check`, `sidebar_collapse_check`, `outline_show_check`.
- Corners: outer panels radius 16, everything inside radius 8 through
  shared styleboxes `inner_hover`, `inner_pressed`, `inner_focus`,
  `inner_popup` (edit one, every user follows).
- Theme settings change a value everywhere it appears: every color with
  the same RGB (alpha kept), every StyleBoxFlat with the same radius
  (read from its first round corner; only its round corners change, so
  the sidebar's square inner corners stay square),
  every font size equal to it. `Syntax` and `Boxes` are left alone
  (Boxes has its own settings, `BoxStyles`).
Save the theme in Godot (Ctrl+S) after editing, then restart the app:
syntax colors and box styles are read when a document opens. The Godot
plugin has no project theme and keeps its built-in boxes, with
indent and brace borders taken from syntax and every header included.

