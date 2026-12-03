# Open items

Unresolved questions and decisions still to make.

- **Memory, not looked at yet** (2026-11-11): ~300M resident; an empty
  Godot project already takes ~204M (the Godot binary ~74M, the NVIDIA
  driver ~60M), Hako's own share ~100M (heap). Suspects: fonts (Unifont
  fallback 11MB loaded whole, distance-field glyphs). Measure first.
  A slim Godot build (export template) would cut both CPU floor and
  memory, but means compiling / patching Godot: out of scope for now.

- **Folder projects: small things from the final review** (2026-11-07),
  deferred: a root deleted then recreated forgets its open folders; the
  1 s check also syncs open folders under a collapsed parent and while
  the filter list shows (~3 ms at 300 entries); two folder projects on
  the same root share routing and open folders; the filter search with
  a root above `$HOME` skips `$HOME`, and symlinked folders are listed
  but not searched; Save As moves a file between projects (follows the
  rule, may surprise); "New project+" does nothing while the Open view
  is shown; Enter in the filter with no folder match opens the hidden
  open-files tree's first match; every folder toggle writes
  `session.json`. Also my call: a deleted root empties the panel,
  open files' rows included (they stay open in the editor).
- **Outline: maybe later** (2026-11-08): a filter box in the pane;
  highlighting the row the caret is in; more languages (C / C++ / Java
  / C# use the box fallback); Python `self.x` attributes; a `def` /
  `func` inside a multi-line string can show as a false row (no
  multi-line string state, `ponytail:` note in `Outline`). Small gaps
  from the final review: Python `else: x = 1` lists `else`; a one-line
  ```` ```code``` ```` hides the headings after it; Enter on a row does
  nothing. From the panel review: expanding the sidebar mid view-swap can pop the outline in opaque for
  a moment (two owners of its visibility: the swap and set_collapsed).
- **Outline regions / toggle: maybe later** (2026-11-08): a region's
  members could nest under it (today they stay in their groups); no
  shortcut for the show / hide toggle; the toggle writes layout.cfg
  even when the value didn't change (only a click calls it today, so
  harmless).
- **CRLF line endings** (2026-11-08): the code editor turns `\r\n`
  into `\n`, so saving a Windows file changes its line endings (silently;
  the text is fine). Remember and write them back if it ever matters.
- **Encodings: maybe later** (2026-11-08): "Convert to UTF-8" (decode
  Latin-1 / Windows-1252 / UTF-16 properly), or save in the file's own
  encoding.
- **Templates: maybe later** (2026-11-07): placeholders (`{date}`,
  `{name}`); a shortcut for a favourite template; rename from the menu.
- **File actions: maybe later** (2026-11-07): the system clipboard (paste into the file manager); the same menu on the
  filter's result list. Right-click in the Open view's tree selects a
  row but opens no menu.
- **AnimatedTree: small things from reviews** (2026-11-07), deferred:
  Up / Down from a selection hidden in a closed folder jumps to the
  top; no keys with nothing selected; `reveal()` may run after the tree
  left the scene; the hover lift is slightly clipped; `_parent_of`
  scans every folder (only the Left key and reveal use it); `reveal()`
  needs the rows to exist (owners fill folders first).
- **Open files tree: small things from the final review** (2026-11-07),
  deferred: arrow keys move the highlight only (Enter switches; the old
  tree switched on every arrow); Ctrl / Shift multi-select has no use
  there; a compact folder merging back slides its whole subtree out and
  an identical one in (~0.2 s of doubled rows); the project bar only
  rebuilds on name changes, so a project turning into a folder project
  under the same name would keep its old look (no code path does it).

- **Startup: create CodeEdits only when first shown?** After "Faster
  startup, part 1" (2026-10-30): 56 CodeEdits cost ~330 ms of ~1.0 s
  (headless), so ~0.3 s to win. Touches dirty checks, saving, session
  views / folds and find. Deferred by human partner: not worth the
  refactor now.
- **Startup: build Settings on first open?** ~261 ms of startup is
  `_ready` with no files, mostly the hidden Settings UI (Boxes category
  ~120 ms). Touches pinning and the settings search. Deferred too.
- **Startup: the frame after the restore** (~171 ms: sidebar rebuild,
  the one parse, restoring folds / scroll) is not broken down yet.
- **Spread a parse over frames?** A maybe, for when box animations
  exist: a parse is one blocking frame (~10 ms at 1500 lines, ~36 ms at
  5000). Build only if that shows as a visible hitch.

- **"New project+" on a folder that's already a project** (2026-11-09):
  still makes a second folder project on the same root; the command
  line switches to the existing one instead (`ProjectList.folder_project`).
  Could do the same.

## Resolved decisions

- **Idle CPU: the realistic target.** Decided 2026-11-11 (human
  partner): CPU first, under 1% was the wish, packaging out of scope.
  Measured: an empty Godot project idles at 2.6%, so ~3% in the
  background / ~5% focused is accepted. Redraw only on change, no
  audio, loop speed by focus. `EdgeFade` stays polling: measured as
  noise, a rewrite isn't worth it.

- **Sidebar fade and no scrollbars.** Decided 2026-11-11 (human
  partner): the sidebar fades into the background toward the code,
  drawn in code (`SideFade`), not a shader; both cost next to nothing,
  this one keeps batching and reads as GDScript, like `EdgeFade`.
  Width tuned by eye to 200px, squared curve. Inner corners square.
  Scrollbars hidden everywhere, the edge fades are the cue; the code
  editor keeps its bars (vertical as a setting, horizontal always).
  My call: the lists' top / bottom fades follow the side fade (split at
  its bands) instead of painting solid panel colour over it.

- **Packaging: the simple route.** Decided 2026-11-09 (human partner):
  no compiling, a quick install. The system's own Godot runs the
  exported `hako.pck` (Godot's slim "export template" player would mean
  compiling Godot, ~30-60 min per Godot update, or patching a prebuilt
  one for NixOS); updates follow git tags; the daily app has its own
  data folder (`hako_daily` feature tag, tested: it works when the
  editor build of Godot runs the pack); the current data was copied in
  once; "Open with" registered, not made the default. My calls: the
  launcher repeats the one-window check in shell (no flashing window),
  the build drops the MCP autoload (a feature override can't switch an
  autoload off: tested). Done: the icon shows on mango, F5 from the
  Godot editor no longer meets the daily app. Sharing Hako later: a
  normal download made with Godot's official export templates.

- **The icon.** Decided 2026-11-09 (human partner): two stacked
  blocks (consecutive text blocks, red then blue outlines, a text line
  in each, a green word in the lower one) on the app's dark rounded
  tile, in the theme's syntax colours. Compared on rendered sheets
  (Godot's own SVG renderer, 128 / 32 / 16 px, dark and light
  backgrounds) against nested boxes, two-box variants and an `h` in a
  box; the stacked blocks stay readable at 16 px.

- **The app is called Hako.** Decided 2026-11-09 (human partner): 箱,
  Japanese for "box" (the boxes drawn around text blocks); `Hako` in the
  title and launcher, `hako` for the command and folders. Only the app
  is renamed: the repo folder stays `textblocks` (Claude's memory is
  keyed to it), the editor plugin stays `bocks`. The user folder moved
  with the name: `app_userdata/TEXTBLOCKS` copied to `app_userdata/Hako`,
  the old one kept as a backup for now.

- **One window.** Decided 2026-11-09 (human partner): a lock file and
  an inbox folder (no sockets, no ports), checked in the app now and in
  the launcher wrapper with packaging; F5 sharing the daily app's lock
  until then is fine. My calls: a handover nobody takes in 2 s is a
  stale lock (process ids get reused); `/proc` instead of
  `OS.is_process_running` (child processes only, found by a real
  two-launch test the headless check had hidden).

- **Command-line opening.** Decided 2026-11-09 (human partner): a
  file not made yet opens empty and is made on the first save
  (gedit / vim style), missing folders too but with a visible message;
  a folder opens as a folder project; files join projects like Open.
  My calls: relative paths use `PWD` (`--path` moves Godot's own
  working folder into the project); plain arguments count only in the
  exported app (`template` feature), in the editor they're Godot's;
  "kept across a restart" dropped (the session never keeps text, quit
  already asks to save).

- **Files with no extension: glyph label, `.` in Syntax.** Decided
  2026-11-09 (human partner): files like `~/Documents/test2` were
  labelled "TXT", so a `txt` language looked like it should match them
  (it never could, matching uses the real extension). The label is now
  the dim file glyph (tree and header); a lone `.` in a language's
  extensions claims files with no extension, Untitled documents
  included (consistent: no extension is no extension). Left as is:
  dot-files like `.bashrc` show the glyph but highlight as `bashrc`
  (their extension for syntax).

- **Outline toggle: first show after starting hidden.** Fixed
  2026-11-09: the split hadn't laid out the outline yet, so measuring
  its closed divider failed (`dragger_positions` error) and the grow
  sat still then jumped. The split is laid out
  (`NOTIFICATION_SORT_CHILDREN`) before measuring. Check
  `outline_show_check`.

- **Sidebar: even gaps, square inner corners.** Decided 2026-11-09
  (human partner): the gap between the main panel and the outline is
  6px, the same as above the toolbar (one block made of parts, rather
  than 12px everywhere); corners are round only on the sidebar's outer
  edges; the collapsed toolbar is round all round. My calls: the rounding
  follows what's shown (first box's top, last box's bottom), so Toolbar
  on top and a hidden outline need no special case; the split gap lives
  in the theme, not the scene, because the outline toggle removes its
  separation override when it ends; "Outer corners" resizes only round
  corners. Later the same day (human partner): corners that change
  animate instead of snapping (the toolbar's with the collapse slide,
  the main panel's with the outline shrink when the toolbar is on top),
  through a style copy on the node while animating, written as an
  exception in `code_rules.md`.

- **Outline: region rows, show / hide toggle.** Decided 2026-11-08
  (human partner): regions list as a flat index of section headers to
  jump to (a file with no language or indents can still be divided and
  indexed), in their own group on top of the language's rows, not
  replacing them. The outline hides completely from a Documents toolbar
  icon (for more room for the page list), remembered, rather than
  shrinking to a clickable header. My calls: Godot's own region check
  (follows the tags and comment markers, like the pragma boxes),
  nameless → "Region", a row the fallback makes of a region line
  (Lua `--+ Setup`) dropped.

- **Outline: own panel, filter, indentation fallback.** Decided
  2026-11-08 (human partner): the fallback lost rows inside folds (the
  box parser skips hidden lines); rather than change the parser (both
  consumers draw from it), files with no patterns are outlined by
  indentation from the text. The outline moved into its own panel
  under the main one, hidden on other views so they get the full
  height, with a filter bar at the bottom that keeps its text across
  documents.

- **Outline pane.** Decided 2026-11-08 (human partner): per-language
  patterns with the box regions as fallback; signals → properties →
  methods, file order with an A→Z toggle; QML as an object tree;
  alongside the files under a remembered divider; GDScript, QML,
  Python, Markdown, shell, cfg (sections only). Patterns built in, not
  user-editable; universal-ctags dropped (an install, no QML, slow per
  keystroke).

- **Files that aren't UTF-8: protect, don't convert.** Decided
  2026-11-08 (human partner): open normally with a notice (a mark on the
  name, since the info panel may be closed, plus a panel row), ask before
  saving in place, keep a BOM. Not converting or saving in the old
  encoding (options 2 and 3 of the 2026-11-07 test).

- **Templates.** Decided 2026-11-07 (human partner): a folder of plain
  files (`user://templates`), delete from the menu too (a submenu, asked,
  to the trash) and "Open templates folder" for the rest; a new
  document keeps the template's extension (`Untitled-3.gd`, highlighted);
  an existing name asks to replace; the name starts as the file's name.
  New button right-click like Save's. Found in the click-test:
  `OS.move_to_trash` needs system paths, `FileOps.trash` globalizes.

- **File actions in the folder panel.** Decided 2026-11-07 (human
  partner): right-click menu with Cut / Copy / Paste / Duplicate /
  Rename / Set extension / Close / Delete in folder projects only (the
  open-files tree lists open files only, so copies wouldn't show); the
  open-files tree gets Close for consistency. Delete always confirmed,
  to the system trash. Clashes auto-named ("copy"), no popup. Acts on
  the whole selection. Rename in a small dialog (not in the row). Set
  extension renames the extension on disk, several files at once. My
  calls: moves carry open tabs (not close + reopen, which would lose
  edits); in-app clipboard only. Keys added the same day (human
  partner): only while the panel has focus, the standard set (Ctrl+X /
  C / V / D, F2, Delete; Set extension and Close menu only),
  rebindable like every other key.

- **Save as.** Decided 2026-11-07 (human partner): right-click the save
  button (like New project, no arrow), Godot's FileDialog (no
  app-styled picker), Ctrl+Shift+S, and the tab follows the new file
  (standard Save as, not "save a copy"). Onto a file open in another
  tab: that tab is replaced (one tab left, focused), asked first only
  when it has unsaved edits, since the dialog's overwrite warning only
  covers the disk (first refused, changed the same day).

- **The Open view on AnimatedTree; tree rows like the header.**
  Decided 2026-11-07 (human partner): big folders show 300 entries and
  a "more" row that loads the next 300 (one control per row; 300 rows
  ~0.19 s after the speed-up, accepted over a smaller page or
  hand-drawn rows); the Open view starts at home with a `~` / `/`
  toggle and a Hidden tick; the more row is a hint (⋯, small text);
  every tree shows files as `EXT name` like the header, the extension
  column 4 letters wide, left-aligned, a cut extension ending in `…`.
  `TreeFade` removed. My calls: natural order, folders first; Hidden
  off by default, both options remembered; arrow keys can land on the
  more row (Enter loads); the full name on hover for a cut extension;
  no live updates in the Open view. This completes the folder-projects
  design; its deferred tree minors stay listed above.

- **Open files tree on AnimatedTree.** Decided 2026-11-07 (human
  partner): opening / closing a file slides its row; the filter stays
  instant. My calls: a project switch, startup and a new common parent
  rebuild at once; a compact folder splitting / merging slides; folder
  rows can be selected. Then (human partner): folder projects' buttons
  show a folder glyph before the name (tooltip = the folder, my call).
  A blue name was tried and dropped (human partner didn't like it).

- **Folder projects.** Decided 2026-11-07 (human partner): a project
  rooted at a folder shows the whole folder, live, files open on click;
  "New project+" from the new-project button's right-click menu; per
  project ticks for hidden files and an extension list; outside files
  go to one shared ordinary project; the filter searches the whole
  folder. Design: `docs/superpowers/specs/2026-11-07-folder-projects-design.md`.
  My calls: the Open view picks the folder; ticks live in the project
  button's menu; polling once a second, only open folders (Godot has
  no folder-change event; the Directory Watcher addon doesn't look
  into subfolders); deepest root wins; files already open elsewhere
  stay; a deleted open file is dimmed, not marked unsaved (narrowed
  from the design); no compact folders in folder projects.

- **AnimatedTree: a tree of real rows.** Decided 2026-11-07 (human
  partner): a `Tree` draws its own rows, so rows below a folder jumped;
  folders now open like `Reveal` with the rows below sliding, and rows
  lift / squish like buttons. Piece 1 of folder projects
  (`docs/superpowers/specs/2026-11-07-folder-projects-design.md`).
  After a click-test (human partner): file / folder glyphs, an
  open-folder glyph while open, and every fold-out slowed from 0.3 s
  to 0.45 s. No addon fitted (searched). My calls: Shift-click replaces
  the selection with the range; a rename is a remove + add.

- **Print through the browser.** Decided 2026-11-07 (human partner,
  mostly prints to PDF): Godot can't print and no printer was set up, so
  Print writes an HTML page and the browser's print dialog does the
  rest. Rejected: `lp` straight to a printer (no dialog, needs CUPS set
  up), opening the file in the default app. My calls: the app's look,
  Ctrl+P, boxes left out (drawn, not text colours), folds print open.
  Then (human partner): a light page, made the default; a "Dark print
  page" tick for the app's look. My call: colours darkened in OKHSL,
  hue kept, at most 45 % lightness.

- **Go to line: a popup.** Decided 2026-11-07 (human partner): a popup
  over the code like most editors, not a section in the Find view. My
  calls: also a tool (icon, pin, search) so it's findable without the
  shortcut; Ctrl+G; line[:column]; past the end goes to the last line;
  no fade (a popup is a window).

- **Sharp text when scaled: MSDF fonts.** Decided 2026-11-07 (human
  partner, after a spike in the app): the hover lift / squish scale the
  whole button, which stretched the rasterised glyphs (blurry, warping
  under the Nearest filter). Every font is drawn from a multichannel
  signed distance field instead. Rejected: hover without zooming text
  (changes the hover standard), Linear filtering (blurs).

- **Toolbar on top.** Decided 2026-11-07 (human partner): a General
  option puts the ToolsBar at the top; collapsed at the top, the editor
  moves down by the bar's height instead of the bar covering the first
  lines (at the bottom it still floats over the code). My calls: a tick
  "Toolbar on top" like "Sidebar on the right" (pinnable, glyph
  md-dock_top), the Settings tools row stays at the bottom. Same day
  (human partner): at the bottom too, the editor moves up to clear the
  collapsed bar; it no longer floats over code anywhere. Then
  (human partner): that freed band, next to the bar, shows the file
  name + Ln / Col / Sel in the header / info panel styles. My calls:
  no folder / date / size, not clickable, a 0.15 s fade in / out (no
  standard kind fit; confirmed by the human partner, now its own row in
  the standards table). Then (human partner): the groups spread over
  the whole row, the name centred; then it stops before the minimap,
  and Ln / Col / Sel start hidden, the name toggling them like the
  panel, with its own saved state (not shared with the panel).

- **Settings as pages.** Decided 2026-11-07 (human partner): the
  accordion became a list of pages (plain rows, lift + squish), a page
  taking over with ← and its title; Tools an icon row at the bottom
  (kept there although it sits right over the ToolsBar's icon row);
  search one flat list `name · page` across pages, a click jumping to
  the setting; Settings reopens on the last page. My calls: page
  switches use `ViewSwap` (a content change), the last page is kept for
  the run only, a jumped-to setting lights up (a new kind, in the
  standards table; confirmed by the human partner, who asked for it
  to hold until the next click: a 0.8 s flash was too quick), the old
  "Tools" category pin is dropped. `Foldable` deleted. Later the same
  day (human partner): the Tools heading opens a Tools page (a row per
  tool, same pins), so the "tools" pin is back; the icon row kept
  although each tool now shows twice.

- **Hover standard.** Decided 2026-11-04 (human partner): one lift for
  buttons and clickable text alike (a lighter shade + a little bigger),
  the opposite of the press squish; buttons keep their subtle
  background / outline hover (it shows the hit area); checkboxes lift
  too; tree / list rows keep their row tint (they can't lift per row).
  No pointing-hand cursor: the cue comes from the app. Hover and press
  share scale, so `Squish` became `PointerFeel` (one component, scales
  multiplied).

- **Animation standards; documents swap.** Decided 2026-11-04 (human
  partner): one animation per kind of change, listed in
  `code_rules.md` (content changes `ViewSwap`, buttons `Squish`, hover
  still open). Documents moved from their own 0.4 s fade-in to the
  content standard: 0.3 s (the standard's timing, not slowed for all),
  keys typed during the 0.12 s fade-out dropped (over typing into the
  wrong document; a cross-fade would break the standard).

- **File header swap.** Decided 2026-11-04 (human partner): the file
  name animates with the info panel (one header, not rows alone);
  always forward (no natural order between documents). Skipped while
  a view swap fades the same header, and only on a real document
  change (refreshes would flicker it). No startup special case: it
  plays under the app fade-in.

- **Every button squishes.** Decided 2026-11-04 (human partner): one
  global hook (`Squish.watch`, `SceneTree.node_added`) over wiring each
  place (every new button would need remembering). Size-based, a fixed
  ~8px narrower capped at 85 %, over one scale for all (85 % lurches a
  wide button, 97 % is invisible on an icon); 8px reproduces the 85 %
  bottom bar and the 97 % titles decided before. Checkboxes / toggles
  skipped. `no_squish` meta when the owner squishes something else.

- **Bottom bar: shorter, press squish.** Decided 2026-11-04 (human
  partner): 50 → 30px by cutting vertical padding (panel 10 → 4,
  buttons 4 → 0) and keeping the 17px icons, over smaller icons with
  some padding left (more room around the hover highlight). Own
  `ToolsPanel` / `ToolsBarButton` variations: the default
  `PanelContainer` / `Button` styles are shared app-wide. Pressing
  squishes to 85 % (97 % is invisible on small icons).

- **App fade-in.** Decided 2026-11-04 (human partner): no splash logo,
  splash + clear colour = app background (#282828), so splash → app is
  one fade, not splash → grey → app. 0.6 s (tried 0.4), started two frames late.
  The document fade skips startup (the app fade covers it). Splash
  colour isn't synced with a changed Background setting: would mean
  writing the exported project's settings, not worth it now.

- **Document fade.** Decided 2026-11-04 (human partner): fade the new
  one in only, over fade-through (the new document ~0.12 s late, keys
  typed meanwhile hit the old one) and a cross-fade (two editors drawn,
  the old one must ignore clicks). Lives in `editor.gd`
  `_on_document_switched`, which every switch goes through.

- **Tree folders fade.** Decided 2026-11-04 (human partner): fade the
  rows' text in / out, over a snapshot wipe (hacky, fragile with
  scrolling) and rebuilding the trees from `Foldable`s (real slide, but
  loses Tree selection, keyboard nav, drop outline, middle-click,
  `scroll_to_item`). Rows below still jump. One `TreeFade` for both
  trees, handed the Tree; reveal fades too. Known corner: a row turning
  unsaved during the 0.1–0.15 s fade gets its old colour back until the
  next refresh.

- **View transitions.** Decided 2026-11-04 (human partner): fade
  through with a 12px nudge, over a plain fade (no direction) and a push
  slide (both views on screen at once: the views would need an overlay
  container instead of the sidebar's column). 0.12 s out + 0.18 s in,
  constants. Header fades with its view. A switch mid-way finishes the
  current swap at once. The shown view is tracked in `_shown_view`
  because `visible` lags during the fade; the fading view's input is off
  so Esc can't hit it twice. Like Squish, the nudge is re-applied after
  the parent's layout.

- **Reveal everywhere, own Foldable, squish.** Decided 2026-11-04 (human
  partner): the info panel's grow + fade became `Reveal`, used by the
  Syntax languages (body built on first open, no more rebuild per fold)
  and the Settings categories. Godot's `FoldableContainer` hides its
  content the moment it folds (and re-hides it if forced visible), so
  closing couldn't animate; first shipped open-only, then replaced by our
  own `Foldable` (title Button + `Reveal`, same names: title, folded,
  folding_changed, expand, fold) once the instant close looked
  inconsistent. One-open-at-a-time moved from `FoldableGroup` to
  `SettingsView` (first open at startup, as the group did). Setting
  `folded` stays instant: the filter re-opens matches on every keystroke;
  pins slide. "Animate the title" meant a press effect: squish (97 %,
  0.15 s) over a brightness flash. Containers reset a child's scale on
  every layout, so `Squish` re-applies after the parent's
  `sort_children`; a tween doesn't keep a RefCounted alive, so the title
  holds it in a meta until done.

- **File info reveal.** Decided 2026-11-04 (human partner): the panel's
  height grows from 0 while its rows fade (the tree below slides with
  it), over fade only (the tree would still jump). Same 0.3 s ease-out
  as the sidebar, its own constant. `FileInfoPanel` became a clipping
  `Container` around a rows box: a `VBoxContainer`'s minimum size can't
  be scaled from script. Rows keep their full height and are clipped.
  Their spacing moved to an `InfoRows` type variation (scripts don't set
  theme overrides).

- **Sidebar slide.** Decided 2026-11-04 (human partner): the editor's
  edge glides while the panel fades, chosen over fade only or a slide
  into the toolbar (both leave the editor width jumping); the editor
  resizes every frame, cheap since the container fix. Timing in a
  constant, 0.3 s after trying 0.2. Reversible mid-way, no slide at
  startup, mirrored on the right. The scroll edge fades are top_level
  (drawn over everything), which drops the panel's modulate, so they
  copy their target's alpha.

- **Fold at the bottom.** Decided 2026-11-04 (human partner): a Godot
  glitch, not the boxes: scrolled to the bottom, a fold clamps the
  scrollbar but CodeEdit keeps drawing from the old top line. Fixed at
  the source (re-set the scroll to itself, after the frame, only when
  the top line and the scrollbar disagree) rather than making boxes
  follow the glitched text. In the shared renderer, so the Godot plugin
  nudges its script editor too; it changes no scroll value, only
  re-syncs.

- **Folded pragma boxes hidden.** Decided 2026-11-04 (human partner):
  a folded `#region` draws no box, only an unfolded one. Built into the
  pragma kind (`RegionKind.boxes_when_folded`), not a Boxes setting:
  only pragma asked for it, a tick can come later. The caret on it
  lights the innermost drawn box around it rather than nothing. Godot
  plugin too.

- **Sub-fold memory.** Decided 2026-11-04 (human partner): Godot
  forgets a child fold once its parent folds, so `FoldMemory` keeps its
  own list (VS Code's behaviour): live re-fold on parent unfold and in
  the session. Standalone only, the Godot plugin leaves the script
  editor's folds alone. A child holding the caret isn't re-folded and is
  forgotten; a line that can't fold any more is dropped. No fold signal
  in CodeEdit, so it syncs on the editor's redraw behind a visible line
  count check, after the frame (folds made during a redraw wouldn't
  redraw again), and before its list is read (a session saved in the
  same frame as a fold).

- **Boxes follow every editor change.** Decided 2026-11-04 (human
  partner): boxes lagged a resize behind (layout read on `resized`,
  before CodeEdit places its scrollbar; a first show clipped them to
  nothing), and settings toggles and zoom never told them. Layout is now
  read at draw time, and the CodeEdit's `draw` triggers a redraw only
  when a layout snapshot changed, chosen over redrawing on every editor
  redraw (caret blinks, judged excessive) and over wiring each setting
  by hand (easy to miss one). Folds were only noticed through the
  scrollbar range, which a file that fits on screen doesn't have (seen in
  short YML / CONF files): the parser now checks on `draw` too, behind a
  visible line count check so a caret blink costs one comparison.

- **Box alphas.** Decided 2026-11-04 (human partner): own Fill alpha
  and Border alpha rows per kind, plus Fill alpha for the caret box,
  over turning alpha on in the colour pickers (rows are visible and the
  filter finds them). Per kind, not one global value: the kinds' border
  alphas differ (comment 16 %, code block 50 %, region 29 %). Percent in
  0.1 steps, since fills sit at 0.8 % (2/255); caret Border alpha stays
  whole (a theme constant, 80 %). Defaults from `theme.tres`, whose box
  fills were committed first.

- **Animated caret box.** Decided 2026-10-30 (human partner): the caret
  box fades in / out (Tweens, a weight per box), crossfading when the
  caret moves to another box; a cut-short fade continues from where it
  is. Timing in constants, not settings (0.2 s in, 0.35 s out after
  trying 0.12 / 0.2). The border gets stronger through a "Border alpha"
  setting (default 80%, border colour kept so syntax colours work),
  chosen over a fixed ×2 or full alpha. The value lives in
  `box_styles.cfg` and on the theme in memory, never in `theme.tres`
  (it held the human partner's uncommitted edits); its default is
  always the renderer's 80, since the theme only holds what the app
  wrote. Godot plugin animates too, built-in values. Editing a box's
  header line makes a new box, so its highlight fades out and in again.

- **Faster startup, part 1.** Decided 2026-10-30 (human partner).
  Measured first (56-file session, headless): ~2.3 s. Built: theme
  values written quietly with one theme change at the end (each slot
  write had refreshed ~1700 controls); one session save and one sidebar
  refresh per restore; a file's CodeEdit goes in the tree before its
  text (shaped once in the theme font, not twice). Now ~1.0 s. Dropped
  after measuring: a shared-font cache (no gain, 4 of 56 files use a
  language font). "CodeEdits only when first shown" was the original
  idea; the open order fix took most of its gain for one line.

- **Resize: documents in a container.** Decided 2026-10-30 (human
  partner): resizing was choppy because all open CodeEdits were
  anchored to a plain `Control`, so hidden ones were resized and, with
  wrap on, re-wrapped every frame (~200 ms per frame, 56 files).
  `EditorArea` is now a `MarginContainer`: containers lay out only
  visible children, like the Godot editor's script tabs. A document
  shown after a resize re-wraps once then. Chosen over anchoring only
  the shown CodeEdit in `switch_to()` (hand-rolls what a container does).

- **Regions & boxes performance.** Decided 2026-10-30 (human
  partner), groundwork for box animations. Measured first: every resize
  frame reparsed, every redraw did pixel math for all regions, every
  session document parsed twice at startup. Built: parse only when
  shown, reparse on folds not resizes, line cache with targeted
  re-reads (`lines_edited_from`, comment/string state followed
  downward), visible-only redraw, regions sorted by the parser, stable
  `Region` identity. Saved region cache between sessions dropped:
  parse-when-shown gets the same startup win without a disk format that
  can go stale. Fully incremental region building still not done (one
  line's indent can close regions far below); the line cache plus a full
  cheap build pass is enough so far. Startup ~2.6 s → ~2.0 s; parsing
  turned out ~10% of it.

- **Boxes start under the header.** Decided 2026-10-27 (human
  partner): indent, brace and pragma boxes skip the header line; folded
  and one-line regions box the line itself; comments unchanged. Left
  edge = leftmost covered line (not strictly the body's indent, so a
  closing `}` at the header's column stays inside); width from covered
  lines only. Caret on the header still highlights the region. The
  Godot plugin gets the same look.
  Amended 2026-11-04 (human partner): an "Include header" tick per kind
  (off by default, not for comments, which always hold their first
  line) boxes the header line too, from the header's indent. Stored as
  `box_header` meta on the kind's stylebox, like Border from syntax.
  The Godot plugin now includes the header for every kind.

- **Settings categories one at a time.** Decided 2026-10-27 (human
  partner): Godot's `FoldableGroup` with `allow_folding_all` (all may be
  closed). The filter still opens every match, taking categories out of
  the group until it's cleared. Opening scrolls the title to the top.
  Syntax languages keep folding on their own.

- **Per-language font.** Decided 2026-10-27 (human partner): a Font
  row at the top of each Syntax language, font only (size and zoom
  global). Default follows the Theme code font; files with no language
  use it too. Set as a font override in `LanguageDelimiters`, allowed by
  the user-data exception in `code_rules.md`. Known gap, accepted: a
  language font's fallback is the Theme code font from when it was set,
  so changing the Theme code font later only reaches those languages'
  missing glyphs after a restart or a new pick.

- **Line guide.** Decided 2026-10-27 (human partner): one guide, global
  (not per language), default 80, 0 = off, set in General. Colour fixed
  in the theme (text RGB, 10% alpha, follows Text through RGB matching),
  not its own Theme value. Godot can't wrap at a column, so it's a
  marker only.
  Amended 2026-11-04 (human partner): a Line guide tick in General hides
  it and keeps the column (0 still hides too). Its alpha is a Theme
  value (default 10 %); the RGB still follows Text, so theme colours now
  keep their current alpha when recoloured. No width setting: Godot
  draws the guide 1px with no theme knob, and drawing our own wasn't
  worth it.

- **Drag Untitled into a folder.** Decided 2026-10-27 (human partner):
  drop on a folder, or on a file meaning its folder. Name field starts
  empty. A taken name is refused with a dim note, never overwritten (too
  easy by accident when dragging). The drop outline is turned on in
  `_can_drop_data`, not `_ready`: Godot draws it under the mouse
  whenever `drop_mode_flags` is set, drag or not.

- **Fullscreen.** Decided 2026-10-27 (human partner): F11 toggles
  borderless fullscreen (not exclusive), rebindable in Keybinds. Not
  remembered across restarts. No Esc exit (Esc already closes Find and
  cancels rebinding). No toolbar button or pin.

- **Code folds across sessions.** Decided 2026-10-27 (human partner):
  folds saved per file in `session.json` beside caret and scroll, as
  line numbers. Restored caret → folds → scroll (a caret inside a fold
  moves to the fold line, accepted). File's modified time differs from
  the saved one → folds dropped, caret left as is. Unsaved edits may
  shift lines, so a dirty file writes no folds; keeping last-saved
  folds instead was turned down as extra state.

- **Caret box highlight.** Decided 2026-10-22 (human partner): only the
  innermost box around the main caret, first and last line count; fill
  only, border unchanged. One global colour (not per kind) in Settings
  → Boxes, alpha from the theme (0.04, tuned in the app). Plugin gets
  the same white built in. Redraws only when the caret enters another
  box.

- **Keywords like `@export`.** Decided 2026-10-22 (human partner):
  `CodeHighlighter` matches words only, so `@export` is a symbol plus
  `export` and never colours. Highlighting left as is (no own
  highlighter, no stripping the `@`); the Syntax panel warns instead,
  the user types `export`.

- **File info rows trim.** Decided 2026-10-22: every single-text row
  trims with "…" like the location did. A long row (the date) held the
  files view at 267px while the split said less, so the sidebar's
  width jumped between views. Found by the collapse check, which now
  pins a narrow split.

- **Sidebar side.** Decided 2026-10-22 (human partner): a General
  toggle (pinnable), not a dropdown; saved in `general.cfg`. Collapsed
  on the right, the toolbar floats bottom-right and the editor gets a
  gap on that side too. Nothing inside the panel is mirrored. Godot
  measures the split offset from the sidebar's side, so a switch flips
  its sign. Standalone only.

- **Collapsible sidebar.** Decided 2026-10-21 (human partner): collapsed
  keeps only the toolbar, floating bottom-left at the sidebar's width,
  drawn above the editor's edge fade; the editor takes the full width
  with a small left gap. Opening a view expands first. `top_level`
  failed (Godot 4.7's split still lays it out), so the sidebar is
  reparented out of the split while collapsed.

- **Box border from syntax.** Decided 2026-10-21 (human partner): per
  kind, border only, colour of the first non-blank character of the
  region's first line; a plain-text word keeps the set Border colour.
  Off by default in the app, on for indent and brace in the Godot
  plugin (no settings there). Stored as meta on the kind's stylebox so
  Settings and the renderer share it without extra wiring.

- **Box styles in Settings.** Decided 2026-10-21 (human partner):
  border, fill and corners per region kind, global (not per
  extension); padding stays out. Indent and brace split into their own
  styles. Alpha kept from the theme, no opacity control; comment boxes
  given the same faint fill so their Fill row shows something.
  Corners keep each corner's ratio. Layout: one block per kind, its
  per-extension tick as the title, a tooltip saying the colours apply
  to every file.

- **Box positioning and padding.** Decided 2026-10-21 (human partner):
  region search stays as is. Not TextServer: it only shapes text and
  knows nothing about lines, folds, wraps or scroll; CodeEdit already
  exposes its shaped results. Positions rewritten around
  `get_scroll_pos_for_line` (the old wrap-off path put boxes below a
  fold 300px low). Padding horizontal only: CodeEdit gives every line
  the same height, vertical room would need `line_spacing` on every
  line, which was turned down. Values in the theme, nesting step a
  constant.

- **Syntax highlighting editor.** Decided 2026-10-20 (human partner):
  Settings category, data in `SyntaxSettings` replaces the hard-coded
  languages in `LanguageDelimiters` (old ones are the defaults). Per
  language: extensions, line + optional block comment (C-like needs
  both), `"` / `'` toggles sharing one colour, named keyword groups
  (comma list, colour). First language wins an extension, first group
  wins a keyword (Godot's own rule was "last wins"); clashes shown in
  Peach with a note. Numbers / symbols / functions / members stay
  global. Panel reworked for the narrow sidebar: editable header
  instead of title + field, short marker fields, wrapping keyword box
  in the group's colour (the one colour set in code, see
  `code_rules.md`). Not done: reordering languages, searching an
  extension in the Settings filter, keyword case options.

- **Slow startup / fallback fonts.** Decided 2026-10-19 (human
  partner): startup with the real session took ~9 s; measured cause was
  Godot's per-glyph system font search for ~40 symbols no font in the
  chain had (Canadian syllabics, legacy computing, a few CJK) in a few
  dotfiles. Not the box parser or the sidebar. Bundled GNU Unifont
  17.0.04 + Unifont Upper (OFL 1.1, +11.3 MB) as last resort and turned
  system search off everywhere, so results don't depend on installed
  fonts. 8.9 s → 1.3 s. Colour emoji show monochrome or as boxes.

- **Numpad keys and project shortcuts.** Decided 2026-10-19 (human
  partner): numpad twins added automatically in `KeybindSettings` (so
  rebinds get them too), not as extra defaults. Projects switch only
  by next / previous (Ctrl+Tab / Ctrl+Shift+Tab, rebindable), no
  Ctrl+1…9. Sidebar shortcuts match modifiers exactly, needed so
  Ctrl+Shift+Tab isn't read as Ctrl+Tab. Numpad with Num Lock off sends
  Insert / End etc. and isn't covered.

- **Project tabs.** Decided 2026-10-19 (human partner): every
  project's files stay loaded, a tab only picks which ones the sidebar
  shows (instant switch, no lost edits). A file lives in one project
  only; opening it again jumps to its project. Name comes once from the
  first real file's folder (old sessions: common folder), renamed by
  double-click; unnamed shows a dim "Untitled" placeholder, not a real
  name, so auto-naming still works. Closing the last project leaves an
  empty one. Full names on outlined buttons, capped at 120px with "…".
  Filter moved to the bottom of the Documents view. Right-click menu
  (Rename, Close project) added so both actions are discoverable;
  double-click and middle-click stay as shortcuts. Not done yet:
  reordering, per-project collapsed folders.

- **Remembered collapsed folders.** Decided 2026-10-19 (human partner):
  store collapsed paths (new folders open expanded). Revealing a file
  expands its folders for good. Prune only at quit, not on close or
  rebuild: filtering and the one-by-one session restore rebuild with
  partial lists and would wipe state. A crash skips the prune, the
  next clean quit catches up. A compact folder row that splits (e.g.
  `src/ui/panels` → `src/ui`) loses its state; fine until it bothers.

- **File info panel.** Decided 2026-10-14 (human partner): no creation
  date (Godot has no API for it, `stat` would be Linux-only) and no
  encoding (the app always reads UTF-8). Open / closed is remembered.
  `SplitMemory` now loads `layout.cfg` before saving so it keeps the
  panel's key.

- **More shortcuts.** Decided 2026-10-13 (human partner): New Ctrl+N,
  Open Ctrl+O, Close Ctrl+W, Settings Ctrl+, ; tabs/spaces and
  auto-indent unbound by default since they rewrite the whole document.

- **Keybinds.** Decided 2026-10-13 (human partner): only our own
  actions (save, find, zoom ×3), not Godot's `ui_*`. A rebind is one
  key replacing all; a default key brings all defaults back. Clashes
  are refused with a note, not swapped. New actions (New, Open, Close,
  indent tools, Settings, more) come as a separate feature.

- **Filter bars.** Decided 2026-10-13 (human partner): documents filter
  on the full path, settings filter restores the folding when cleared.
  Settings rows are marked with the `setting_row` group (not guessed
  from layout), so a label and its control hide together; General's
  label + spinbox pairs became one row each. Boxes only filters the
  kinds of the selected extension.

- **Pinned category toggles.** Decided 2026-10-13 (human partner): a
  pinned category closes Settings only when it's the only one open;
  otherwise it opens Settings / folds the rest. Closing keeps the
  folding, so the gear reopens it as left.

- **Non-text file warning.** Decided 2026-10-13 (human partner): detect
  by a NUL byte in the first 8 KB (as git / grep do), not by extension,
  so `Makefile`, `.bashrc`, `.nix` stay fine. Warn with Open anyway
  rather than refuse, since UTF-16 text has NUL bytes too. Saving a
  binary opened as text can corrupt it.

- **Zoom is Code size.** Decided 2026-10-13 (human partner): zoom
  changes the existing Theme → Code size (saved, one setting) rather
  than a temporary zoom on top of it. Ctrl + wheel only over the code
  editor. Ctrl + 0 resets to `theme.tres`, not to a size saved earlier.

- **Scroll and caret kept.** Decided 2026-10-13 (human partner): scroll
  and caret (not scroll only) survive reload, the indent tools and
  restarts, by line number (no content matching). `DocumentView` holds
  capture / restore / replace_text. Session `views` applied when a
  document is first shown, since Godot ignores scroll on a hidden
  `CodeEdit`; until then the saved view is written back as is. Saved on
  quit too; a crash keeps the last saved views.

- **Auto reload toggle.** Decided 2026-10-13 (human partner): General
  tick, default on (unchanged behavior). Off still watches the file and
  asks Reload / Keep mine. Keep mine takes the disk text as the saved
  baseline so the document shows unsaved, rather than overwriting the
  file at once (that would throw away the outside edit unasked).

- **Languages start from no delimiters.** Decided 2026-10-13 (human
  partner): known languages added `'` / `"` on top of Godot's defaults,
  so `.json` / `.nix` kept `'` despite `allow_single = false` and an
  apostrophe could hide folds; Save As added comment markers twice.
  `configure` now clears string and comment delimiters first, so each
  file type has only its own.

- **No default quotes for unknown file types.** Decided 2026-10-13
  (human partner): Godot's default `'` / `"` string delimiters made
  apostrophes in prose open multi-line strings, and lines inside a
  string never fold, so `.md` folds looked random. `configure` now
  clears them (see the entry above); Untitled docs go
  through `configure` too. Heading-based folding for `.md` not
  attempted (Godot doesn't expose custom fold rules).

- **Auto-indent: per-language comment markers.** Decided 2026-10-13
  (human partner): comment lines come from `CodeEdit.is_in_comment`, so
  each document's own delimiters count (block comment middles too) and
  no parser of our own. Documents without delimiters (`.conf`, `.md`,
  Untitled) fall back to `#`. Comment lines starting with `*` get one
  extra space (common `/** * */` layout); keeping each middle line's
  offset from the opener was the more exact, bigger option.

- **Indent settings, indent tools in Tools.** Decided 2026-10-13 (human
  partner): General gets "Indent with spaces" and "Indent size". Size
  is live on every document (no text rewrite). Style is only set when a
  document is created, not in `GeneralSettings.apply()`, or every
  setting change would undo per-document toggles. Opened files detect
  their style from the first indented line, so Tab doesn't mix tabs
  into a spaces file. The tabs/spaces toggle and auto-indent moved to
  Tools; Indentation category removed (stale pins are dropped by
  `PinBar._load`).

- **Auto-indent and comments.** Decided 2026-10-13 (human partner):
  `#` comment lines take the next code line's level (comments usually
  describe what follows), falling back to the last code line's level at
  end of file. Commented-out code (`#` at column 0 from Ctrl+K) moves
  too. Per-language markers added the same day (below).

- **Sidebar polish.** Decided 2026-10-13 (human partner): 6px between
  Settings content and its scrollbar via a `MarginContainer` (styling
  the scrollbar would change every scrollbar, the code editor's too);
  6px room before tree / list item icons through theme constants.
  Upward-fading gradient highlights were built and reverted:
  `StyleBoxTexture` + `GradientTexture2D` can't round corners and it
  didn't fit. Rounded would need a custom `StyleBox` script drawing its
  own polygon; revisit only if wanted.

- **Match brackets.** Decided 2026-10-13 (human partner): Godot's
  built-in `auto_brace_completion_highlight_matching`, pairs limited to
  `() [] {}` (set once in `_build_code_edit`), on by default. It only
  highlights with the caret on the outer edge of the pair and underlines
  instead of coloring green; good enough. A custom green/red highlighter
  is the upgrade if that changes.

- **General settings.** Decided 2026-10-13 (human partner): user-facing
  CodeEdit options move out of `_build_code_edit` into `GeneralSettings`
  (`user://general.cfg`), shown as the first Settings category. Scrollbar
  hides through `visibility_layer`, not `visible` (CodeEdit keeps
  resetting `visible`). Ticks are pinnable, a pin flips the tick; minimap
  width and region tags aren't (no single action). Region tags are two
  free text fields. Defaults match the old hard-coded values (spaces and
  tabs shown, minimap width 50).

- **Edge fade everywhere.** Decided 2026-10-13 (human partner): one
  generalized `EdgeFade` instead of copies. It's a `top_level` overlay
  that copies the target's rect each frame (so it can sit inside
  containers like `ScrollContainer`), finds the Tree's internal
  scrollbar, takes its color from the nearest `normal`/`panel`
  `StyleBoxFlat` up the parents, and leaves a visible scrollbar
  uncovered. Same 24px height everywhere.

- **Ctrl+S.** Decided 2026-10-13 (human partner): `save` input action
  like `find`, handled in `editor.gd` (saving belongs to the editor, not
  the sidebar), same path as the toolbar save button.

- **Unsaved documents in orange.** Decided 2026-10-12 (human partner):
  Catppuccin Peach `#fab387` (matches the Mocha text color), stored as
  `Documents/colors/unsaved` in the theme, no Settings row yet. Shown on
  tree rows, Untitled list rows and the header name; not on parent
  folders. Dirty = text differs from what was loaded/saved, so undoing
  back clears it. `DocumentManager.dirty_changed` fires only on flips;
  the check compares the whole text per keystroke (fine for now, on the
  performance list).

- **File label as documents header, small toolbar.** Decided
  2026-10-12 (human partner): the current file label replaces the
  toolbar as the documents header; toolbar moves under the divider with
  a second divider before the tree, and shrinks to half height
  (`ToolbarButton`: 10px glyph, 1px vertical padding, fixed size, not
  tied to Small text size). The file label row takes the ← Title
  header's height (`Sidebar._match_header_heights`) so views don't
  jump. Its labels are padded to the name's height so they center the
  same way at any row height.

- **Current file label.** Decided 2026-10-12 (human partner): extension
  badge first (uppercase, bold via `FontVariation` embolden, 10px),
  Border-colored dot, then the name; placeholder `TXT` (dimmed) for no
  extension. Bold follows the app font: `ThemeValues` re-bases any
  `FontVariation` built on the default font. Vertical alignment centers
  the ink of capitals (and the dot) on the name's capitals, measured
  through `TextServer` glyph bounds in `CurrentFileLabel`; a fixed pixel
  nudge was tried and rejected (aligned baselines, not middles). Dot
  stays the Border color even though it's faint.

- **Sidebar view header.** Decided 2026-10-12 (human partner): toolbar
  only in the documents view; other views get one shared header row
  (← back + glyph + title, glyph taken from the button that opens the
  view; titles in `Sidebar._view_titles()`). Back arrow on the left so
  it isn't confused with the toolbar's ✕ (close document). Divider is
  an `HSeparator` with a 1px `StyleBoxFlat` in the Border color, so the
  Border theme value recolors it (theme values only touch
  `StyleBoxFlat`). Kept in `sidebar.gd`, no separate header component
  until headers need per-view buttons.

- **File browser: double-click, multi-select, close folder.** Decided
  2026-10-12 (human partner): single click selects, double-click /
  Enter opens; Ctrl/Shift-click multi-select opens all selected files
  on Enter (or double-click, if Godot keeps the selection). Folder
  toggle uses `item_mouse_selected` because `item_selected` doesn't
  fire on an already selected row. Middle-click a folder in open
  documents closes all its files, one Save dialog after another.
  Search results switched to double-click / Enter the same day.

- **Find & Replace.** Decided 2026-10-11 (human partner): a sidebar
  view like Open / Settings (not a bar over the editor), Match case and
  Whole word only (no regex, no search across files, no match counter),
  Ctrl+F through an input action (`find`), Esc closes. Opened from a new
  Settings → Tools category, pinnable like any setting. Highlight uses
  the accent RGB so it follows the Accent theme value. `FindReplace`
  (logic) is separate from `FindReplaceView` (UI); check script
  `standalone/find_replace_check.gd`. Match counter between ↑ ↓
  added the same day (human partner). Find view buttons got a filled
  look (`BoxButton`); its hover adds an accent border because the
  normal hover (6% white) is the same grey as the fill.

- **Undo history and file loads.** Decided 2026-10-11 (human partner):
  opening a file clears undo history, so ctrl+z can't empty it. Reloads
  (Reload button, silent reload on disk change) keep undo, so an outside
  overwrite can be undone, like VS Code.

- **Fonts in Theme settings.** Decided 2026-10-11 (human partner):
  installed fonts (`OS.get_system_fonts()`, loaded as `SystemFont`) plus
  Browse… for a file (`FileDialog`, native chooser, tested working);
  saved as a family name or an absolute path. All fonts listed for code
  too, no monospace guessing. Every chosen font falls back to
  DepartureMono Nerd so the icon glyphs keep working; a font that's gone
  falls back to the default. "Default" means the shipped font for both
  rows (first version made code follow the app font; human partner
  didn't want that), so `CodeEdit` has its own font in `theme.tres`.

- **Theme settings: named values, matched by value, saved in user://.**
  Decided 2026-10-10 (human partner): a short list of named values
  instead of a raw theme browser (text color alone sits in 12+ slots);
  `user://theme.cfg` on top of `theme.tres` (the app can't and shouldn't
  write the editor's file). `ThemeValues` records every color / radius /
  font size at startup and updates the ones whose original matches, so
  `theme.tres` stays the default and two values never merge. `CodeEdit`
  got its own font size so Code size and Text size are independent.
  Flat buttons: decided to show hover backgrounds (non-flat buttons over
  an empty `normal`).

- **Pinning settings to the ToolsBar.** Decided 2026-10-10 (human
  partner): right-click menu to pin/unpin; a pinned category opens
  Settings with only it unfolded; Indent / AutoIndent became default
  pins (can be unpinned), gear fixed last; drag to reorder. Built as a
  `Pinnable` child node per item (has-a) plus `PinBar` on the ToolsBar.
  Single region-kind ticks left out (per extension). Gotchas: a pin's
  glyph change must update its button in place (freeing a button
  during its own `pressed` fails); simulated clicks don't reach
  `PopupMenu` items, so menu items were tested by emitting `id_pressed`.

- **Settings: auto-save, no Save/Revert.** Region kinds used to preview
  live and need Save, closing reverted. Decided 2026-10-10 (human
  partner): every toggle saves at once, simpler for settings added
  later. Indent toggle and auto-indent are one-shot actions, not
  settings; they live in both the toolbar and the Indentation category.

- **Theme corners: 16 outer, 8 inner, shared styleboxes.** Only a
  handful of styles had rounded corners; hovers, cursors, focus
  outlines, popups, tooltips and category titles were on Godot's 3px
  defaults. Decided 2026-10-10: outer panels 16, everything inside 8
  through four shared `inner_*` styleboxes. Focus outlines kept, rounded.
  Category fold arrows hidden (FoldableContainer can't move them),
  folded state shown by a dimmer title.

- **Godot MCP: Godot MCP Native over letsagents `godot-mcp`.** The old
  bridge removed its `McpRuntime` autoload whenever its plugin shut
  down, so runtime calls silently timed out, and editing open scenes as
  text got overwritten by the editor. Compared letsagents, Godot AI
  (hi-godot), Godot MCP Native (yurineko73) and bebabinlarsson-blip's
  Godot-MCP (looked like an unlabelled copy of Godot AI, ruled out).
  Decided 2026-10-10: MCP Native, pure GDScript (no npm/Python), edits
  scenes through the editor, keeps runtime eval and breakpoints. Addon
  `addons/godot_mcp/` gitignored, registered locally as `godot-native`
  (HTTP, port 9080). Gotchas: only ~30 core tools on by default (enable
  more in its panel); server listens on all interfaces with no auth by
  default; `run_project` without a path runs the open scene, not the
  main one.

- **One project theme for every visual value.** 87 per-node overrides
  and duplicated color constants made every style change a hunt.
  Decided 2026-10-09: `standalone/theme.tres` as `gui/theme/custom`,
  holding UI styles plus custom types `Syntax` and `Boxes` (human partner
  chose to include syntax and box colors). `BoxRenderer` falls back to its
  built-in colors when `Boxes` is missing, since the plugin runs inside
  the Godot editor without the project theme. Background `ColorRect`
  became a `Panel` (ColorRect can't read a theme). Watch out: an open
  Godot editor can overwrite `project.godot` and drop the theme setting —
  reload the project after editing it by hand.

- **Syntax highlighter: one per document, never shared.** A single
  `CodeHighlighter` per language was reused across documents. Godot binds
  a highlighter to one TextEdit and caches colors by line number, so other
  documents drew the last-opened one's colors at wrong columns (`func` as
  `f`+`unc`). Present since highlighting was added (`3d17176`), found
  2026-10-09. Building per document is cheap; the cache was removed.

- **Region kinds: per-extension opt-out, not per-language rules.**
  JSON looked like it folded every key/value run; asked whether boxes
  were duplicated for braces and indent (they aren't, one kind per line).
  Real cause: quote delimiters were added with `line_only = true`, which
  makes Godot ignore the closing quote, so lines starting with a string
  faked string-block folds and hid braces after strings. Fixed the
  delimiters; dropped the planned string-block kind (nothing left to box).
  Decided 2026-10-09: user toggles kinds per extension in a sidebar panel
  (live preview, Save, Revert to saved, close reverts). A disabled kind
  only stops opening boxes, classification is unchanged so other boxes
  still close correctly. Extension list comes from open files + saved
  sections, no hard-coded list. Untitled docs: all kinds off. Godot
  plugin keeps every kind on.

- **Open files tree root: deepest common parent, compact folders.**
  First tried "folder of the file closest to `/`", which split siblings
  (`docs/` and `addons/bocks/` under `textblocks` became separate roots).
  Decided 2026-10-09: root = common parent of all open files, single-child
  folder chains merged into one line. Trade-off: files in `~/Documents`
  plus `~/Claude/...` push the root up to home.

- **File picker search: whole disk, threaded, capped.** A lazy tree from
  `/` can only filter what's been expanded, so search reads the disk
  instead. Human partner chose whole-disk over selected-folder scope.
  Decided 2026-10-09: background `Thread`, home first, skip hidden /
  symlinked / system dirs, 200-result cap, flat result list.

- **Tree: never create items inside mouse selection.** Godot's `Tree`
  blocks `create_item` during mouse selection events, so lazy-loading a
  folder from `item_collapsed` returned null items. `_populate` is called
  with `call_deferred` from that signal.

- **Box renderer: never index the live editor with cached parser text.**
  `RegionParser` snapshots each line's text, but reparses are debounced
  (80ms), so redraws in between can see a live line shorter than the
  snapshot. Decided 2026-10-09: anything passed to `CodeEdit` position
  lookups (`get_pos_at_line_column` etc.) reads lengths from
  `code_edit.get_line()`, not `LineData.text`.

- **Standalone editor scene: scene-defined nodes over script-side
  `.new()`.** Both `editor.gd` and `sidebar.gd` were duplicating nodes
  their own `.tscn` already instanced (double sidebars, double
  buttons). Decided 2026-10-08: mark scene nodes
  `unique_name_in_owner` and bind them in script with
  `@onready var x = %Name`; scripts only wire signals and build
  non-visual state (`DocumentManager`) in `_ready()`, never construct
  controls the scene already owns.

- **Standalone editor: parse-on-open needs an explicit trigger, and
  folding needs an explicit enable.** Two separate reasons boxes didn't
  show up on a freshly opened document (found 2026-10-08, debugged live
  via the Godot MCP bridge rather than guessing from source): (1)
  `RegionParser` only reparses on `text_changed`, which never fires for
  content set before `attach()` — needs an explicit
  `attachment.update_current()` call, deferred one frame so
  `can_fold_line()` has layout to read; (2) a bare `CodeEdit.new()` has
  line folding off by default (the script editor's instance has it on
  via editor settings), so `can_fold_line()` always returned `false`
  and silently starved every region kind that gates on it — comment and
  brace regions don't gate on `can_fold`, which is why only those ever
  rendered. Both are one-line fixes in `document_manager.gd`, not a
  parser change.

- **Region width caching: memoize per `Region` instance.**
  `_get_region_width` walked the whole region body (plus per-line wrap
  counts) on every redraw trigger, including plain scrolling/resize, even
  though the intrinsic text width only changes when the parse result
  does. Cached in `_width_cache`, keyed by `Region` instance, cleared in
  `_on_regions_updated()` since a real reparse creates new `Region`
  instances anyway — old entries become naturally unreachable, no manual
  pruning needed. Changed 2026-10-30: `Region` objects are now reused
  across parses, so the explicit clear is what keeps widths right; also
  cleared on resize (wrapping changes widths).

- **Dead code: delete, don't park.** The earlier abandoned generation
  (`bocks_module.gd` and friends, root `control.gd`/`test.gd`) was kept
  around out of fear of losing something reusable. Confirmed nothing live
  referenced any of it and the standalone editor's `control.gd` was
  itself part of the same abandoned attempt, not a second real consumer.
  Deleted 2026-10-07 — git history is the safety net, not a folder of
  unused files. Recorded as a standing rule in `code_rules.md`.

- **Shared core seam: generalise by `CodeEdit` + document id, not
  `ScriptEditorBase`.** The standalone editor (building now, multiple
  documents) needs the same attach/detach lifecycle the plugin already
  has, but doesn't have a `ScriptEditorBase`. Decided 2026-10-07:
  `BocksAttachment` takes a plain `CodeEdit` plus a host-supplied
  `document_id` (a `Script` for the plugin; whatever the standalone editor
  uses for its documents), so each host only supplies "when does a
  CodeEdit appear/disappear."

- **Region detection: pluggable `RegionKind` strategies.** Wanted to
  check whether the fold/comment/pragma detection approach was sane
  enough to extend with brace-matching (JSON, C-like languages) before
  committing to the broader refactor scope. Decided 2026-10-07: keep
  `RegionParser`'s open/close stack as the generic engine (sound for any
  nestable kind), replace the hardcoded classification with a list of
  swappable `RegionKind` objects. Originally deferred supporting multiple
  region boundaries on one line as a v1 simplification — revised once
  the brace kind was actually built and tested (see below): opening
  stayed one-per-line (trailing `{` only), but closing needed full
  per-line scanning, since real brace code/JSON rarely puts a closing
  `}` alone on its own line.

- **Brace-matching region kind: full per-line scan for closes, not
  leading-character check.** First attempt only checked whether `}` was
  the line's first non-whitespace character, matching the original
  "one boundary per line" simplification. Testing against a real JSON
  config file showed this breaks immediately — `value: 5 }`, `}, {`,
  `});` are all far more common than a lone `}` on its own line. Fixed
  by scanning each line's unquoted `{`/`}` characters left to right,
  tracking depth, and counting every time depth goes negative (an
  "unmatched close" available to close an open region) before resetting
  — correctly handles multiple closes on one line (`}}`) too. The
  generic close-loop retests the same line against each successively-
  outer open region (which indent-based closing relies on for
  legitimately cascading through several levels at once), so each line
  hands out at most one close per open region via a per-line consumed
  counter, rather than closing every remaining level with the same
  line.

- **Performance: debounce over true incremental parsing.** `RegionParser`
  reparses the whole document on every edit; true incremental (partial-
  range) reparsing is hard because region open/close state is contextual
  — a single line's indent change can affect regions far from the edit.
  Decided 2026-10-07: debounce with an 80ms one-shot `Timer` instead
  (reparse once typing pauses, not per keystroke). Confirmed sufficient
  at ~1500 lines; true incremental parsing stays an escalation path if
  debounce ever stops being enough, not built now. Extended 2026-10-30:
  line cache (only edited lines read again), see "Regions & boxes
  performance".

- **Fold glitch: fix `_is_region_visible`, not timing.** Two
  frame-deferral theories were tried and disproved by direct
  instrumentation (see `tasks.md` 2026-10-07) before finding the real
  cause: `_is_region_visible` trusted `visible_line_range`/
  `last_full_visible_line`, which disagree with each other and drift
  after a fold. Fixed by deciding visibility from the already-computed
  pixel position instead of those two properties.

- **Off-screen region height: disambiguate using `visible_line_range.x`
  only.** Fixing the fold glitch exposed `_get_region_height` treating
  any negative `get_pos_at_line_column` result as "below viewport" (a
  region scrolled past above the viewport rendered as spanning the whole
  screen). `visible_line_range.x` (`get_first_visible_line()`) was the
  one bound that stayed reliable in every sample captured during the fold
  investigation — used that to tell "above" from "below" instead of
  `last_full_visible_line`, which does not.

- **Wrapped-line width: match the existing indent-to-pixels pattern.**
  `_get_region_width`'s wrapped-continuation branch double-counted
  `gutters_width` and used `indent_size * indent` (character-count units)
  instead of `indent_width * (indent / indent_size)` (the pixel
  conversion `_get_region_pos` already uses). Matched that pattern,
  dropped the redundant `gutters_width` term.
