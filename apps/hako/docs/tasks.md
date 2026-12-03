# Tasks

Confirmed task log. One entry per confirmed task; mark done as completed.
Never cleared — this is the history, not a scratchpad.

## 2026-10-07 — Docs setup

- [x] Create `docs/` with `features.md`, `code_rules.md`, `open_items.md`,
      `tasks.md`.

## 2026-10-07 — Dead code deletion

- [x] Delete the abandoned earlier generation: `bocks_module.gd`,
      `bocks_renderer.gd`, `parser.gd`, `editor_context_manager.gd`,
      `code_edit_interface.gd`, `records.gd`, root `control.gd`/
      `control.gd.uid`/`control.tscn`, root `test.gd`/`test.gd.uid`.
      Grep-checked first: nothing live referenced any of them.
- [x] `git init` the project (wasn't a repo yet despite having
      `.gitignore`/`.gitattributes`), baseline-committed current state first
      so the deletion had an undo point.
- [x] Verified live in Godot: project loads with no errors, boxes still
      draw on an open script. Committed.

## 2026-10-07 — Shared core seam

- [x] New `addons/bocks/bocks_attachment.gd` (`BocksAttachment`, has-a
      `RegionParser`/`BoxRenderer` lifecycle): `attach(code_edit,
      document_id)`, `detach(document_id)`, `update_current(code_edit)`,
      `cleanup_all()` — generalises `bocks_main.gd`'s per-`CodeEdit` setup
      so the standalone editor (multi-document, in progress) can reuse it
      instead of re-wiring it against `ScriptEditorBase`, which only the
      plugin host has.
- [x] Fixed a leak found while extracting: `_on_script_close` dropped the
      `RegionParser` from its dict without freeing it (a bare, unparented
      `Node`) — now freed in `detach()`.
- [x] Fixed a null-check-order bug in `_update_current_editor` (was calling
      `get_base_editor()` before checking `current_editor` for null).
- [x] `bocks_main.gd` trimmed to plugin-specific signal wiring only,
      delegates everything else to `attachment`.
- [x] Verified live in Godot: loads clean, boxes draw, closing/reopening a
      script tab still works. Committed.

## 2026-10-07 — Region detection refactor

- [x] New base `addons/bocks/region_kind.gd` (`RegionKind`): `detect`,
      `can_open`, `find_end` virtuals plus a `syntax_type`.
- [x] `region_kind_pragma.gd`, `region_kind_comment.gd`,
      `region_kind_code.gd` — the same 3 behaviours `RegionParser` always
      had, pulled out of one hardcoded if/elif + match chain into one file
      each, so a future brace-matching kind (JSON, C-like languages — one
      boundary per line is enough, not building it yet) can be added as one
      new file without touching the parser's main loop.
- [x] `RegionParser` now holds `kinds : Array[RegionKind]` (catch-all
      `RegionKindCode` last) instead of the old if/elif + match.
- [x] Cleaned up along the way: `is_region_start`/`is_region_end`/
      `is_comment` are now queried once per line in `_parse_line_data` and
      cached on `LineData`, instead of being re-queried from `code_edit`
      inside the close-check on every line of an open region.
- [x] Verified live in Godot: loads clean, boxes draw identically on a
      script with folds, comments, and `#region`/`#endregion` blocks.
      Committed.

## 2026-10-07 — Performance: debounce reparse

- [x] `RegionParser` is now actually added to the scene tree
      (`code_edit.add_child(parser)` in `BocksAttachment.attach()`) so it
      can own a `Timer` — it wasn't parented before, a `Timer` child on it
      would never have fired.
- [x] One-shot `Timer` (`REPARSE_DEBOUNCE_SECONDS = 0.08`), created in
      `_ready()`, `timeout` connected to `update_finalized_regions`.
- [x] `on_text_changed()` now calls `reparse_timer.start()` instead of
      reparsing immediately — restarts the 80ms window on every keystroke,
      only the pause after typing stops triggers the real reparse.
      `on_changed()` (fold/unfold) and `on_gutter_clicked()` stay
      immediate — discrete clicks, not rapid-fire like typing.
- [x] Verified live in Godot: typing in a ~1500-line script feels
      responsive, boxes still update correctly after a short pause.
      Committed.

## 2026-10-07 — Correctness: fold glitch

Boxes under a fold used to stay hidden until scrolling far enough, then
disappear again scrolling back. Used `superpowers:systematic-debugging`
after two wrong fixes:

- [x] Wrong theory 1: assumed stale per-frame caching, deferred
      `update_boxes()` by a frame. Reverted — didn't change anything.
- [x] Wrong theory 2: deferred *all* triggers (including scroll), not just
      content-change ones. Reverted — output was byte-identical to not
      deferring at all, disproving the timing theory entirely.
- [x] Gathered real evidence instead: temporary prints of
      `visible_line_range`, `last_full_visible_line`, and
      `get_rect_at_line_column` per region, reproduced before/after fold
      and after scrolling each way.
- [x] Root cause found: `get_rect_at_line_column` (used for position) was
      fold-aware and correct the whole time. `_is_region_visible` was the
      bug — it compared raw line numbers against `visible_line_range`/
      `last_full_visible_line`, and those two properties disagree with
      each other and with reality right after a fold
      (`last_full_visible_line` jumps correctly on fold but then drifts by
      the scroll delta instead of recomputing on later scrolls).
- [x] Fix: `_is_region_visible` now decides from the already-computed
      pixel position/height instead of comparing line numbers against
      those two unreliable properties.
- [x] That exposed a second, pre-existing bug it had been masking:
      `_get_region_height` treated *any* negative `get_pos_at_line_column`
      result as "below viewport" — a region whose end had scrolled past
      above the viewport rendered as spanning the whole screen instead.
      Fixed by checking `end_line < visible_line_range.x` first (the one
      bound that stayed reliable in every sample captured).
- [x] Removed the diagnostic prints and a leftover dead commented-out
      block in `update_boxes()`.
- [x] Verified live: fold no longer hides boxes either direction, the
      "spans the whole screen" regression introduced mid-fix is gone.
      Committed.

## 2026-10-07 — Correctness: wrapped-line width bug

Found while testing the fold fix: a wrapped line inflated its region's box
width even when not visually longer than the main line.

- [x] Root cause: `_get_region_width`'s wrapped-continuation (`i > 0`)
      branch double-counted `gutters_width` (already accounted for once in
      the function's final return, cancels cleanly for `i==0` lines, has
      nothing to cancel it for `i>0`), and converted indent to pixels with
      the wrong units (`indent_size * line_data.indent` — multiplying two
      character-counts together — instead of the pixel-conversion idiom
      already used in `_get_region_pos`: `indent_width * (indent /
      indent_size)`).
- [x] Fix: matched `_get_region_pos`'s existing pattern, dropped the
      redundant `gutters_width` term.
- [x] Verified live: wrapped-line box width now matches actual rendered
      content. Committed.

## 2026-10-07 — Performance: cache region width

- [x] Memoized `_get_region_width`'s expensive body-walk in
      `_width_cache`, keyed by `Region` instance, cleared on
      `regions_updated` (real reparses create new `Region` instances
      anyway, so old cache entries become naturally unreachable).
- [x] Verified live: boxes render at the correct width while
      scrolling/resizing/typing, no behavior change, just not recomputed
      on every redraw. Committed.

## 2026-10-07 — Brace-matching region kind

Fills the extension point built during the region detection refactor
(JSON, C-like languages, for the standalone editor).

- [x] First attempt: open on trailing `{`, close on leading `}` (first
      non-whitespace char on the line), string/comment-guarded via
      `is_in_string`/`is_in_comment`. Tested live against a real JSON
      config file — opens correctly, but closes don't, because real
      brace code/JSON rarely puts a closing `}` alone on its own line
      (`value: 5 }`, `}, {`, `});` all broke it).
- [x] Redesigned closing per the human partner's proposed approach: scan
      each line's unquoted `{`/`}` left to right, track depth, count
      every time depth goes negative (an unmatched close) before
      resetting to 0 — handles multiple closes on one line too.
- [x] Handled a found-while-implementing correctness issue: the generic
      close-loop retests the same line against each successively-outer
      open region (needed for indent-based closing to cascade through
      several levels at once legitimately), which would let one `}`
      incorrectly close every remaining open brace region. Added a
      per-line `brace_closes_consumed` counter so each line only hands
      out as many closes as it actually has.
- [x] New `addons/bocks/region_kind_brace.gd` (`RegionKindBrace`), two
      cached `LineData` fields (`trailing_brace_open`,
      `unmatched_close_count`), added to `RegionParser.kinds` before the
      `RegionKindCode` catch-all.
- [x] Verified live against the same JSON file: regions open and close
      correctly, including mid-line closes and multiple closes per
      line. Committed (scratch `test.json` used for testing left out of
      the commit).

## 2026-10-07/08 — Standalone editor: scene + Godot MCP tooling

- [x] Built the standalone editor shell: `editor.tscn`/`editor.gd`
      (root), `sidebar.tscn`/`sidebar.gd` (Open/Save/document list),
      `document_manager.gd` (multi-document lifecycle on top of
      `BocksAttachment`), `language_delimiters.gd` (per-extension string/
      comment delimiter setup). Registered as the project's main scene.
- [x] Set up `letsagents/godot-mcp` so Claude Code gets a live bridge
      into the running Godot editor/game (scene tree, screenshots,
      eval, runtime errors) instead of manual back-and-forth. Addon kept
      out of version control (`addons/godot-mcp/` gitignored, dev
      tooling only); the autoload + enabled-plugin entries it needs in
      `project.godot` are committed.
- [x] Reworked `editor.tscn`/`sidebar.tscn` to stop double-instancing:
      both scripts' `_ready()` were calling `.new()` and adding child
      controls the `.tscn` already instanced declaratively, producing
      duplicate buttons/sidebars. Fixed with `unique_name_in_owner` +
      `@onready var x = %Name` bindings, root `.tscn` now carries the
      `anchors_preset` the script used to set manually. Verified live via
      MCP (`screenshot`, `get_runtime_errors`): no duplicates, no errors.
- [x] Box drawing in the standalone editor, debugged live via MCP
      (`eval`, `screenshot`, `get_scene_tree`) instead of guessing from
      source alone:
    - [x] Root cause 1: `document_manager.gd` set `code_edit.text` to
          the file's content, then called `attachment.attach()` — but
          the parser only reacts to `text_changed`, which never fires
          for text already set before it connects. Fixed with an
          explicit `attachment.update_current.call_deferred(code_edit)`
          right after `attach()` (deferred because `can_fold_line()`
          needs a frame of layout after the node enters the tree).
    - [x] Root cause 2: a bare `CodeEdit.new()` has line folding
          disabled by default (unlike the script editor's instance,
          which has it on via editor settings) — confirmed live with
          `eval`'s `is_line_folding_enabled()`. `can_fold_line()` always
          returned `false`, starving every region kind gated on it
          (indent-based `RegionKindCode`, pragma `#region` blocks) —
          only comment/brace regions don't check `can_fold`, which is
          why only those rendered. Fixed with
          `code_edit.set_line_folding_enabled(true)` in
          `_create_code_edit()`.
    - [x] Verified live: comment, brace, and indent-based boxes all
          render correctly and nest together on initial document open,
          no typing required first. Committed.

## 2026-10-08 — Standalone editor: remember session on restart

- [x] `DocumentManager` persists open documents + active path to
      `user://session.json` (`{"paths": [...], "active": "..."}`) and
      restores them on startup. `restore_session()` reopens each saved
      path (skipping any that no longer exist on disk) and re-selects
      the saved active one; called from `editor.gd._ready()` after
      signal wiring.
- [x] Verified live via the Godot MCP bridge (`play_scene`,
      `get_scene_tree`, `stop_scene`/`play_scene` to force a fresh
      subprocess): opened 3 documents, restarted the scene, all 3 came
      back with the correct one active.

## 2026-10-08 — Standalone editor: close document (middle-click)

- [x] `Sidebar`: `ItemList.item_clicked` wired to detect
      `MOUSE_BUTTON_MIDDLE`, emits `document_close_requested(path)`;
      `remove_document(path)` strips the entry from `paths` and the
      `ItemList`.
- [x] `DocumentManager.close_document(path)`: detaches
      `BocksAttachment`, frees the `CodeEdit`, removes it from
      `code_edits`; if the closed doc was active, switches to the
      next-most-recent remaining one (or clears `active_path` if none
      left).
- [x] `editor.gd` wires `sidebar.document_close_requested →
      document_manager.close_document` and
      `document_manager.document_closed → sidebar.remove_document`.
- [x] Bug found by the human partner testing it live: closing a
      *non-active* document never persisted — `close_document` only
      called the session-save helper inside the "was this the active
      doc" branch, so a reopened session still showed the closed
      document. Fixed by switching the whole session-save trigger to
      be signal-driven instead of sprinkled call sites: added
      `document_saved` and `document_switched` signals alongside the
      existing `document_opened`/`document_closed`, connected all four
      to one `_on_session_changed` handler in `connect_signals()`
      (called from `_init`) that always calls `_save_session()`. Also
      makes `save_current()` trigger a session save (catches a
      freshly-saved document that wasn't active yet).
- [x] Verified live: middle-click on a non-active document in the
      sidebar removes it from the list (confirmed via `eval`'s
      `emit_signal("item_clicked", ...)` — Godot's `Expression` class
      doesn't parse `signal.emit(...)` syntax, `Object.emit_signal()`
      works); restarting the scene afterward restored only the
      remaining documents, confirming the fix.

## 2026-10-08 — Standalone editor: new document + icon toolbar

- [x] `DocumentManager.new_document()`: creates a blank `CodeEdit` under
      a synthetic `Untitled-N` id (no `language_delimiters.configure()`
      yet — extension unknown until saved). Refactored the shared
      blank-`CodeEdit` setup (anchors, scrollbar, minimap, line
      folding) out of the old `_create_code_edit(path)` into a private
      `_build_code_edit()` helper, reused by both `open_file()` and
      `new_document()`; introduced `_register_document(id, code_edit)`
      to centralise the attach/emit/switch bookkeeping both paths
      share.
- [x] `needs_save_path()` (true when `active_path` is empty or not
      `is_absolute_path()`) and `save_as(new_path)`: moves the active
      doc from its old key (synthetic or real) to a real path —
      detaches/re-attaches `BocksAttachment` under the new id, calls
      `language_delimiters.configure()` now that the extension is
      known, writes the file, and reuses `document_closed`/
      `_register_document` (→ `document_opened` + `switch_to`) so the
      sidebar updates itself through the exact same signal wiring
      close/open already use — no new sidebar-side rename logic
      needed.
- [x] `editor.gd`: extracted the repeated `FileDialog` boilerplate from
      `_on_open_requested()` into `_show_file_dialog(mode, on_selected)`,
      reused for both Open and the new Save-As flow. `_on_save_requested()`
      now checks `needs_save_path()` first; `_on_new_requested()` /
      `_on_close_requested()` added (the latter closes
      `document_manager.active_path` — a toolbar shortcut alongside the
      existing per-item middle-click close).
- [x] Sidebar toolbar switched from text buttons to Nerd Font icon
      glyphs (New/Open/Save/Close — clarified with the human partner
      that Save should also become an icon for consistency, and that
      Close is a new active-document toolbar shortcut, not a
      replacement for middle-click). Bundled a single Nerd Font TTF
      (`standalone/fonts/JetBrainsMonoNerdFontMono-Regular.ttf`, copied
      from the system's Nix store rather than vendoring a whole font
      family) and verified the exact codepoints used
      (`fa-file`/`fa-folder_open`/`fa-save`/`fa-xmark`, U+F15B/F07C/
      F0C7/F00D) actually exist in that font's cmap via `fontTools`
      before writing them into `sidebar.tscn`, rather than trusting
      pasted glyph characters.
- [x] Verified live end-to-end via the Godot MCP bridge
      (`emit_signal("pressed")` on each button, `screenshot` to confirm
      glyphs render instead of tofu): New creates `Untitled-1` in the
      sidebar; Close removes the active doc; Save on an untitled doc
      opens a Save-file dialog instead of writing to the bogus
      synthetic path, picking a path writes the file to disk and
      renames the sidebar entry from `Untitled-N` to the real filename;
      a second Save on it goes straight through with no dialog. No
      runtime errors throughout. Committed.

## 2026-10-08 — Standalone editor: watch active document's file

Godot has no filesystem-watch API for arbitrary OS paths (only the
editor-only `EditorFileSystem`) — used polling instead.

- [x] `DocumentManager`: one shared `Timer` (`WATCH_POLL_SECONDS = 1.0`),
      created in `_init()` and parented to `editor_area`, polls
      `FileAccess.get_modified_time()` on the *active* document only (per
      the literal request — not every open tab).
- [x] Tracks a "last known disk" baseline per path (`_loaded_text`,
      `_known_mtime`), recorded via a new `_record_disk_state(path, text)`
      helper at every point the in-memory buffer is made to match disk:
      `open_file()`, `save_current()`, `save_as()`, and the new
      `reload_active()`. Added explicit `file.close()` calls in
      `save_current()`/`save_as()` (previously relied on scope-exit
      auto-close) so the write is flushed before the immediately-following
      mtime read, avoiding a race.
- [x] `_check_active_file_changed()`: no-ops for untitled docs
      (`needs_save_path()`), a file deleted externally, or a path already
      flagged via `_conflict_path` (guards against re-prompting every poll
      tick while a conflict is unresolved). On a real mtime change,
      compares the live `CodeEdit.text` against the baseline — equal means
      no unsaved edits, so hot-reload silently; different means a real
      conflict, emits new signal `external_change_detected(path)`.
- [x] New public `reload_active()` (loads disk content into the active
      `CodeEdit` — relies on the existing `text_changed` → `RegionParser`
      debounce to reparse, no manual `update_current()` needed since the
      parser is already attached) and `overwrite_active()` (calls the
      existing `save_current()`, which now also updates the baseline).
      `close_document()` cleans up the two new per-path dictionaries and
      clears `_conflict_path` if it was set for the closed path.
- [x] `editor.gd`: new `_on_external_change_detected(path)` builds a
      `ConfirmationDialog` relabeled `ok_button_text = "Overwrite"` /
      `get_cancel_button().text = "Reload"` (reusing the existing
      free-on-hide idiom), wired `confirmed`/`canceled` to
      `overwrite_active`/`reload_active`.
- [x] Verified live via the Godot MCP bridge: external edits to a clean
      (unmodified) active document hot-reload silently with no dialog; an
      in-memory edit plus an external change together trigger the
      conflict dialog, confirmed via `get_scene_tree` and the dialog's
      actual `dialog_text`/button labels; pressing "Reload" discards the
      in-memory edit; pressing "Overwrite" writes the in-memory edit to
      disk (confirmed by reading the file back), winning over the
      external change; an active untitled document never triggers a
      watch check. One test-methodology false alarm along the way:
      directly `emit_signal`-ing the dialog's `canceled`/`confirmed`
      bypasses `AcceptDialog`'s internal `hide()` (which a real button
      press triggers before emitting the signal), leaking an "exclusive
      child window" that blocked a second dialog — not an app bug;
      re-tested by pressing the actual button nodes instead, which
      confirmed the real flow is clean. No runtime errors. Committed.

## 2026-10-08 — Fix: box rendering overflowing into the minimap

Human partner reported the standalone editor's boxes don't account for
minimap width the way the plugin does. Shared `box_renderer.gd`, so both
consumers were equally affected — the plugin just never showed it since its
editing pane is usually wide enough that boxes rarely reach the minimap
edge.

- [x] Root cause 1: `editor_width` (`editor_size.x - minimap_width -
      gutters_width`, already correctly minimap-aware) was computed in
      `_update_editor_visual_data` but never actually used anywhere —
      `_get_region_width()` returned a width based purely on measured text,
      unclamped. Fixed by clamping the returned width to
      `gutters_width + editor_width - start_pos_x` (the available space
      before the minimap begins).
- [x] Verified live via the Godot MCP bridge (`screenshot`,
      `inspect_node` on the `BoxRenderer` to confirm `editor_width`/
      `gutters_width`/`minimap_width` math): boxes stopped overflowing, but
      still overlapped the minimap by a few pixels — reported back by the
      human partner from the screenshot.
- [x] Root cause 2, found by re-reading `_draw_boxes()`: `rect.grow_
      individual(0, 0, BOX_PADDING, 0)` — `Rect2.grow_individual`'s
      signature is `(left, top, right, bottom)`, so this grew the box's
      *right* edge by `BOX_PADDING` (10px) instead of the bottom, bleeding
      every box 10px further right than computed regardless of the new
      clamp. The bottom-padding intent (breathing room between stacked
      region boxes) was always the goal; the argument order was simply
      wrong. Fixed by swapping to `grow_individual(0, 0, 0, BOX_PADDING)`.
- [x] Verified live: boxes now stop cleanly short of the minimap with no
      overlap, bottom padding between stacked regions still present, no
      runtime errors. Committed.
- [x] Human partner reported the `grow_individual` fix (root cause 2)
      visually regressed box width after further use — reverted that one
      line back to `grow_individual(0, 0, BOX_PADDING, 0)`, kept the
      `editor_width` minimap clamp (root cause 1). Verified live, no
      errors. Committed as part of the next entry below.

## 2026-10-08 — Standalone editor: syntax highlighting

Human partner asked whether `RegionParser` and a syntax highlighter could
share one parse pass instead of two. Analysis (no code change from this
question alone): they're genuinely separate Godot subsystems —
`is_in_comment()`/`is_in_string()`/fold detection are O(1) lookups backed
by the delimiter system (`add_comment_delimiter`/`add_string_delimiter`),
while `CodeHighlighter` is a separate draw-time-only colorizer with its own
copy of color regions. Not worth unifying; the only real duplication is a
few lines of region config appearing twice, not a performance problem.

- [x] `language_delimiters.gd`: one `CodeHighlighter` built per language
      bucket (`gd`, `json`, `c_like`), cached in `_highlighters` and reused
      across every document of that language instead of rebuilt per-file.
      Assigned to `code_edit.syntax_highlighter` right where delimiters are
      already configured in `configure()`.
- [x] Verified live: GDScript keywords colored, JSON strings/numbers
      colored correctly on real project files, no runtime errors.
      Committed together with two pending items the human partner had made
      direct edits for (vscroll-bar visibility fix, line-number/fold
      gutters) and the box-padding revert above.

## 2026-10-08 — Standalone editor: aesthetic pass

Human partner's vision: shared background across all sections matching the
`CodeEdit`'s own background, sidebar as a lighter floating rounded panel,
toolbar buttons stretching full width instead of cramped left, a second
empty panel reserved for future buttons, and (deferred, visual approach
undecided) per-panel collapse. Colors/radius pinned directly to the
human partner's existing "Nino" app theme (`#282828` base, `#87af5f`
accent, `#cdd6f4` text, 16px radius) rather than invented — the
`frontend-design` skill's own guidance is to follow a pinned-down brief
exactly rather than spend that freedom on a generic default.

- [x] Shared base theme: full-rect `Background` `ColorRect` behind the
      layout in `editor.tscn`; `document_manager.gd._build_code_edit()`
      overrides `CodeEdit`'s `normal`/`focus`/`read_only` styleboxes to the
      same base color plus a shared font override, so the canvas and the
      gaps around the floating panel read as one surface.
- [x] `sidebar.tscn` restructured into two floating `PanelContainer`s
      sharing one rounded `StyleBoxFlat` (16px radius, 1px border, lighter
      bg than base): `NavPanel` (toolbar + document list, `size_flags_
      vertical = 3` to fill available height — missing this first collapsed
      the whole panel to a 36px sliver with invisible contents, the first
      bug found live) and an empty `ToolsPanel` below it, reserved,
      intentionally built with no children yet.
- [x] Toolbar buttons: `flat = true` + `size_flags_horizontal = 3` so they
      stretch evenly across the panel instead of bunching left.
      `DocumentList`'s own panel stylebox swapped to `StyleBoxEmpty` so it
      blends into `NavPanel` instead of drawing a second boxed look, with
      a restrained accent-tinted (`#87af5f` @ 25% alpha) selection
      highlight — the one deliberate accent moment, per the frontend-design
      principle of spending boldness in one place.
- [x] Font swap: replaced the toolbar's JetBrains Mono Nerd Font with
      Departure Mono Nerd Font Mono (per request), verified live via
      `fontTools` that it carries the same icon glyph codepoints
      (`fa-file`/`fa-folder_open`/`fa-save`/`fa-xmark`) before relying on
      it, applied across code, document list, and toolbar buttons for one
      consistent typeface app-wide.
- [x] Second bug found live: the new icon button glyphs rendered as
      genuinely empty strings, not tofu — pasting Nerd Font PUA characters
      through the file-write tool silently drops them. Fixed the same way
      as earlier this session: a Python script injecting the exact UTF-8
      bytes for each codepoint directly into `sidebar.tscn`.
- [x] Third bug found live: a `top_level = true` `ColorRect` meant to sit
      *behind* the layout instead painted over everything, because
      `top_level` also changes canvas draw ordering, not just transform
      inheritance. Fixed by changing `StandaloneEditor`'s root from
      `HBoxContainer` to plain `Control`, moving the real layout into a
      child `HBoxContainer` ("Layout") so `Background` and `Layout` are
      ordinary draw-ordered siblings; `editor.gd`'s `$Sidebar`/
      `$EditorArea` paths updated to `$Layout/...`.
- [x] Follow-up: wrapped `Sidebar` in a `MarginContainer` (`SidebarMargin`,
      inset on left/top/bottom) so the floating panel clears the window's
      outer edges instead of touching them; right-side gap already came
      from `Layout`'s existing child separation. `editor.gd`'s `sidebar`
      path updated to `$Layout/SidebarMargin/Sidebar`.
- [x] Verified live throughout via the Godot MCP bridge (`screenshot`,
      `inspect_node` to catch the zero-height panel and empty-glyph bugs,
      `get_runtime_errors` clean at each step). Collapsible panels
      intentionally not built — visual approach not decided yet. Committed.

## 2026-10-08 — Standalone editor: indent style toggle (tabs ↔ spaces)

First button in the previously-empty `ToolsPanel`.

- [x] `DocumentManager.toggle_indent_style()` flips the active
      `CodeEdit`'s `indent_use_spaces` and rewrites every line's leading
      whitespace via `_convert_indentation()`: each full `indent_size`-wide
      unit becomes `indent_size` spaces or one tab; a sub-unit remainder
      stays as spaces (can't be a partial tab). `_indent_width()` measures
      mixed leading whitespace (tab = `indent_size`, space = 1).
- [x] `uses_spaces()` exposes the active document's state for the UI.
- [x] `IndentButton` (`sidebar.tscn`, `%IndentButton`) swaps between the
      spaces and tabs glyphs via `Sidebar.set_indent_icon()`; `editor.gd`
      refreshes it on every `document_switched`, so each document shows its
      own indent style. Committed.

## 2026-10-09 — Standalone editor: auto indent button

Second `ToolsPanel` button, next to the indent toggle. Runtime port of the
idea behind Godot's own auto-indent (normalise indentation from relative
nesting), since the script editor's version isn't exposed to a plain
`CodeEdit`.

- [x] `DocumentManager.auto_indent()` → `_auto_indent()`: stack of seen
      indent widths. Deeper line pushes a level, shallower line pops back to
      the matching level, then the line is rewritten as `stack.size()` units
      of the document's current style (tabs or spaces). Blank lines and
      `#` comment lines are skipped (left as-is) so they don't break nesting.
- [x] `AutoIndentButton` (`%AutoIndentButton`) → `Sidebar.auto_indent_requested`
      → wired straight to `document_manager.auto_indent` in `editor.gd`.
- [x] Algorithm and indent conversion checked in a headless test. Committed.

## 2026-10-09 — Standalone editor: editor margin + scroll edge fade

Human partner wanted the `CodeEdit` off the window's top/bottom edges, and
text to fade out at those edges when there's more content scrolled past
them.

- [x] `editor.tscn`: `EditorArea` wrapped in `EditorMargin`
      (`MarginContainer`, 8px top/bottom — same as `SidebarMargin`, so the
      editor lines up with the floating panel). `EdgeFade` overlay sits as
      a sibling of `EditorArea` inside the same container, so it stacks on
      top with no anchors needed; `mouse_filter = IGNORE`.
- [x] New `edge_fade.gd` (`EdgeFade`): watches one `CodeEdit`'s vertical
      scrollbar in `_process`, shows the top strip when `value > 0` and the
      bottom strip when `value < max_value - page`, redraws only when either
      flag flips. Strips drawn with `draw_polygon` per-vertex colors
      (`DocumentManager.BASE_COLOR` → transparent, 24px), no textures.
- [x] `editor.gd`: `editor_area` path updated to
      `$Layout/EditorMargin/EditorArea`; `_on_document_switched` points
      `edge_fade.target` at the active document's `CodeEdit` (null when all
      closed, handled by `is_instance_valid`).
- [x] Verified live via the Godot MCP bridge: gap above line 1, bottom
      fade only at top of file, both fades mid-scroll. Known trade-off: the
      fade also covers gutter/minimap/scrollbar ends. Committed.

## 2026-10-09 — Box renderer: stale-text column errors

`get_runtime_errors` returned 37 `get_rect_at_line_column` "p_column >
text[p_line].length()" errors from `_get_region_height`
(`box_renderer.gd`). Could not reproduce afterwards (startup, indent
toggle, document switching, scrolling) — they may have been leftovers from
an earlier run in the error buffer.

- [x] Likely cause fixed anyway: `_get_region_height` used the parser's
      cached `end_line_data.text.length()` as a column into the live
      editor. Within the 80ms reparse debounce a shortened line makes that
      column out of range. Now uses `code_edit.get_line(end_line).length()`.
      Only place in the addon mixing cached `LineData.text` with live
      editor positions. Committed.
- [ ] Not covered: deleting whole lines then redrawing before reparse could
      leave `end_line` itself out of range (different error). Not seen yet.

## 2026-10-09 — Standalone editor: open files tree

Flat `ItemList` of file names couldn't tell same-named files apart and
showed nothing about where files live. Replaced with a tree of only the
open files, nested by their real folders.

- [x] New `open_files_tree.gd` (`OpenFilesTree`, a `Tree`). `set_paths()`
      rebuilds on every open/close: root = deepest common parent folder of
      all open files, folders created as deep as each path needs.
- [x] Compact folders: a folder holding only one subfolder and no files
      is merged into one line (`addons/bocks`), like VS Code.
- [x] Folder/file glyphs (`FOLDER_GLYPH` / `FILE_GLYPH` constants,
      Nerd Font U+F07B / U+F016) prefixed to item text, no textures.
      Folders not selectable; full folder path in tooltip.
- [x] Click file → `document_selected`, middle-click → close. Active file
      highlighted via `Sidebar.reveal()` on every `document_switched`;
      `_revealing` flag stops that from re-emitting selection.
- [x] Untitled documents (no path) go to an `UnsavedSection` below the
      tree, visible only when non-empty. Saving moves them into the tree.
- [x] Compact styling: `draw_guides = 0`, `v_separation = 0`,
      `item_margin = 10`, font size 14. Committed.

## 2026-10-09 — Standalone editor: sidebar file picker + disk search

Open button no longer pops a `FileDialog`; the sidebar swaps the open
files view for a file picker. Save As still uses `FileDialog` (needs a
name field).

- [x] `sidebar.tscn`: `NavBox` holds `DocumentsView` (open files tree +
      unsaved section) and `PickerView`; Open button toggles between them.
- [x] New `file_explorer.gd` (`FileExplorer`, a `Tree`): disk tree rooted
      at `/`, lazy — a folder is read only on first expand (placeholder
      child shows the arrow). `reveal()` expands down to the active file.
      Click folder toggles it, click file → `file_activated`. Rebuilt each
      time the picker opens so new files show up.
- [x] New `file_picker.gd` (`FilePicker`, on `PickerView`): owns search
      bar, explorer, results list and search. Typing swaps the tree for a
      flat results list (`name  ~/folder`, full path in tooltip). Enter
      opens first result, Escape (`ui_cancel` in `_input`) closes picker.
- [x] New `file_search.gd` (`FileSearch`): whole-disk file name search on
      a `Thread`, 0.2s debounce, generation counter cancels stale scans.
      BFS from `$HOME` first, then `/`. Skips hidden, symlinked (loop risk)
      and `SKIPPED_DIRS` system folders. Stops at `MAX_RESULTS` (200).
      Results batched back to main thread via `call_deferred`.
- [x] Search bar themed: `BASE_COLOR` background, 8px radius, accent
      border + caret on focus.
- [x] Verified headless (search, Enter, Escape) and live via MCP. Committed.
- [ ] Enter picks first found, not best match (BFS order can surface an
      older copy elsewhere in home first). Rank by closeness to active
      file if it bites.
- [ ] `.uid` files appear in results. Filter if noisy.

## 2026-10-09 — Region kinds: string blocks + per-language opt-in panel

- [x] ~~String-block kind~~ dropped. Root cause of the "quote runs fold"
      was `_quote_strings` passing `line_only = true`: Godot then ignores
      the closing quote, so the rest of the line counted as string. Fake
      string-block folds on `""`/key-value runs, and `"b": {` got no brace
      box. Fixed to `line_only = false`; headless check on JSON: `[ ]`
      indent box, nested `{ }` brace boxes, comment block all correct.
- [x] `kind_name` on `RegionKind`, `RegionParser.kind_names()` (from static `create_kinds()`), parser
      `disabled_kinds` (skip opening, keep classification),
      `BocksAttachment.set_disabled_kinds`. Check: headless, `indent` off
      leaves no indent regions.
- [x] `RegionKindSettings` (`ConfigFile`, `user://region_kinds.cfg`,
      section = extension, key `disabled`). Check: headless round-trip.
- [x] `DocumentManager` applies saved kinds on open/rename (untitled: all off);
      `apply_region_kinds(ext, names)`. Check: JSON `indent` off persists
      across reopen.
- [x] Region kinds panel (kinds: pragma, comment, brace, indent) + ToolsBar button: extension picker, checkbox per
      kind, live preview, Save, Revert (to saved), closing reverts.
- [x] Update docs (`features.md`, `open_items.md`).

## 2026-10-09 — One project theme

- [x] `standalone/theme.tres` (generated once via `ResourceSaver`): default
      font + sizes, type styles (PanelContainer, LineEdit, OptionButton,
      Tree, ItemList, Button, Label, CheckBox, CodeEdit, Panel), variations
      `DimLabel` / `SmallButton`, custom types `Syntax` and `Boxes`. Set as
      `gui/theme/custom`. Check: headless, values match old overrides.
- [x] Strip styling overrides + sub_resources from `sidebar.tscn` /
      `editor.tscn`, Background ColorRect → Panel, drop script-side
      `add_theme_*` and `EDITOR_FONT` / `TEXT_COLOR` / `BASE_COLOR`;
      EdgeFade reads CodeEdit stylebox. Check: headless resolved values
      unchanged, then live look.
- [x] Syntax colors read from theme `Syntax` in `LanguageDelimiters`.
- [x] Bugfix (found during theme work, present since `3d17176`): one
      `CodeHighlighter` was shared by every document of a language. Godot
      binds a highlighter to one TextEdit and caches colors by line, so
      other documents drew its colors at wrong columns (`f`+`unc`). Now one
      highlighter per document, cache removed. Headless repro before/after.
- [x] Box colors read from theme `Boxes` in `BoxRenderer`, current dict as
      fallback (plugin in Godot editor).
- [x] Docs: `features.md`, `open_items.md`, `code_rules.md` theme rule.

## 2026-10-09 — Resizable sidebar

- [x] `Layout` HBoxContainer → `HSplitContainer`, sidebar starts at 200
      (min width stays 200), grabber icon hidden via theme (1px
      transparent `ImageTexture`). In 4.7 `split_offset` is an absolute
      position: offset = sidebar width, below 200 clamps to the minimum.
- [x] `split_memory.gd` on `Layout`: restore offset from
      `user://layout.cfg` on ready, save on drag end.
- [x] Docs.

## 2026-10-09 — Box styleboxes in the theme

- [x] Theme `Boxes` = 3 `StyleBoxFlat` (`comment`, `region`, `code`)
      replacing the 6 colors; padding as `expand_margin_right = 10`.
      `BoxRenderer` uses them, builds today's boxes as fallback (plugin).
- [x] Docs.

## 2026-10-10 — Settings view

- [x] `SettingsView` + `SettingsButton` (replaces `RegionKindsButton`).
      Region kinds moved into a `FoldableContainer` "Boxes" category,
      auto-save on toggle (Save/Revert removed).
- [x] "Indentation" category: tabs/spaces toggle + auto-indent, wired to
      the existing sidebar signals (toolbar buttons stay).
- [x] Rounded inner styles: shared `inner_hover` / `inner_pressed` /
      `inner_focus` (radius 8) in the theme for every hover, pressed,
      cursor, focus, popup, tooltip still on Godot's 3px defaults.
- [x] Category titles: fold arrows hidden (transparent texture), title
      panels radius 8, folded titles dimmer.
- [x] Settings text shrinks with the panel (ellipsis); checkboxes back
      to no background (inherited Button pressed style).
- [x] Old MCP removed (`addons/godot-mcp`, `godot` entry); MCP Native kept.
- [x] Docs: `features.md`, `open_items.md`, `code_rules.md`.

## 2026-10-10 — Pin settings to the toolbar

- [x] `Pinnable` (child node: id, glyph, label, activate) + `PinBar` on
      `ToolsBar` (`HFlowContainer`): toolbar built from
      `user://toolbar.cfg`, defaults indent + auto-indent. Hard-coded
      indent buttons removed, indent glyph stays live.
- [x] Right-click menu: pin / unpin from Settings items and toolbar.
- [x] Pinned category opens Settings on it, others folded.
- [x] Drag to reorder pins, saved on drop.
- [x] Settings items show their glyph (Pinnable writes glyph + label
      into its parent), Indentation buttons at file-picker size (14).
- [x] Docs: `features.md`, `open_items.md`, `code_rules.md`.

## 2026-10-10 — Hover on flat buttons, Theme settings

- [x] Buttons non-flat with an empty `Button` normal style, so hover /
      pressed show the rounded `inner_*` backgrounds.
- [x] `ThemeValues`: named values (text, accent, background, panel,
      border, outer/inner radius, text/small/code size) applied to every
      matching theme item, saved in `user://theme.cfg`, reset.
- [x] Theme category in Settings: one row per value (picker / spin box,
      reset), Reset all, pinnable.
- [x] Docs: `features.md`, `code_rules.md`, `open_items.md`.
- [x] Colour picker popup themed (`PopupPanel` uses `inner_popup`) and
      smaller (160px square, no modes / swatches / intensity).
- [x] Picker labels at small text size, popup opens beside the sidebar.
- [x] Number fields (Theme rows, picker R/G/B) at small text size via
      `SmallSpinBoxLineEdit`.

## 2026-10-11 — Fonts in Theme settings

- [x] `ThemeValues`: `app_font` (default_font) and `code_font` (CodeEdit,
      empty = follow app font). `FontChoice` turns a family name or file
      path into a `Font` with DepartureMono Nerd as fallback (icons keep
      working); missing font → default.
- [x] Theme rows: dropdown (Default, Browse…, system fonts), `FileDialog`
      (native when available), reset.
- [x] Code font "Default" = the shipped DepartureMono, not the app font
      (`CodeEdit` gets its own font in `theme.tres`).
- [x] Docs.

## 2026-10-11 — Undo stops at file load

- [x] `open_file` clears undo history after loading, so ctrl+z no longer
      empties the file.

## 2026-10-11 — Find & Replace + Tools category

- [x] `FindReplace` logic (next / previous with wrap, match case, whole
      word, replace, replace all as one undo step) + headless check.
- [x] `FindReplaceView` sidebar view (find, replace, ↑ ↓, options,
      Replace, Replace all), live highlight, Esc closes.
- [x] Settings → Tools category with Find & Replace button, both
      pinnable; view searches the active document.
- [x] Ctrl+F opens the view / focuses the find field.
- [x] Docs.

## 2026-10-11 — Find view: match counter, button look

- [x] Match counter between ↑ ↓ ("3 / 12", "– / 12", "0 / 0"),
      updates on typing, options, jumps, replace, document switch
      and document edits.
- [x] `BoxButton` theme variation (filled, inner radius) on Replace,
      Replace all, ↑ ↓.
- [x] Docs.

## 2026-10-12 — File browser: double-click, multi-select, close folder

- [x] Folder toggles on every click, even when already selected.
- [x] Double-click / Enter opens; Ctrl/Shift-click selects several
      files, opened together.
- [x] Middle-click a folder in open documents closes all its files,
      one Save dialog per unsaved file.
- [x] Docs.

## 2026-10-12 — Search results open on double-click

- [x] Search results: click selects, double-click / Enter opens.

## 2026-10-12 — Sidebar view header + divider

- [x] Toolbar only in documents view; other views show a header
      (← back, glyph + title); 1px Border-colored divider under both.
- [x] Docs.

## 2026-10-12 — Current file label

- [x] `CurrentFileLabel` above the documents tree: bold small
      uppercase extension (dimmed `—` when none) + name at section
      title size; bold follows the app font.
- [x] Tweaks: smaller extension, Border-colored dot between labels,
      placeholder `TXT`.
- [x] Docs.

## 2026-10-12 — File label as header, toolbar below

- [x] Current file label becomes the documents header (height matches
      the ← Title header); toolbar moves under the divider, second
      divider before the tree.
- [x] Toolbar at half height: `ToolbarButton` variation (10px glyph,
      1px vertical padding).
- [x] Docs.

## 2026-10-12 — Hide broken symlinks in the file browser

- [x] File browser skips files whose link target is missing.
- [x] Search results skip broken symlinks too (and include hidden
      files, human partner's edit).

## 2026-10-12 — Unsaved documents in orange

- [x] `dirty_changed` signal; tree rows, Untitled list and header name
      turn Peach (`Documents/colors/unsaved`) while a document has
      unsaved edits.
- [x] Docs.

## 2026-10-13 — Ctrl+S saves

- [x] `save` input action (Ctrl+S) → same path as the toolbar save
      button (Save As for Untitled).
- [x] Docs.

## 2026-10-13 — Edge fade on every scroller

- [x] `EdgeFade` works on any scroller (Tree, ItemList, ScrollContainer,
      CodeEdit), color from the nearest background; attached to the
      five sidebar scrollers.
- [x] Docs.

## 2026-10-13 — General settings

- [x] `GeneralSettings` (`user://general.cfg`) applies the CodeEdit
      options; `DocumentManager` uses it instead of hard-coded values.
- [x] General category in Settings: scrollbar, minimap, minimap width,
      line numbers, fold gutter, spaces, tabs, wrap, region tags,
      middle mouse paste. Applied live to every open document.
- [x] Pinned toggles flip their checkbox; General toggles pinnable.
- [x] Docs.

## 2026-10-13 — Bracket matching

- [x] Built-in `auto_brace_completion_highlight_matching` for `() [] {}`,
      "Match brackets" tick in General (default on, pinnable).
- [x] Docs.

## 2026-10-13 — Sidebar polish

- [x] Settings content keeps 6px off the scrollbar (`MarginContainer`).
- [x] Tree / list highlight leaves room before the icon glyph.
- [x] ~~Selected and hover highlights fade upward (vertical gradient,
      square corners).~~ Built, then reverted: without rounded corners
      it didn't fit.
- [x] Docs.

## 2026-10-13 — Auto indent fixes comment lines

- [x] `#` comment lines take the level of the next code line; trailing
      comments (no code after) take the last code line's level. Text after
      `#` untouched.
- [x] Docs.

## 2026-10-13 — Indent settings in General, indent tools to Tools

- [x] General: "Indent with spaces" toggle (default off) and "Indent
      size" SpinBox 1–8 (default 4). Size applies live to every open
      document (no text rewrite); style only set when a document is
      created.
- [x] Opened files detect their style from the first indented line,
      falling back to the default.
- [x] Tabs/spaces toggle and auto-indent buttons move into Tools;
      Indentation category removed. Stale `indentation` pin skipped.
- [x] Docs.

## 2026-10-13 — Auto indent uses each language's comment markers

- [x] Comment lines found with `CodeEdit.is_in_comment` (the document's
      own markers, block comment middles included); `#` fallback when
      the document has no markers. Comment lines starting with `*` get
      one extra space so block stars stay aligned.
- [x] Docs.

## 2026-10-13 — No default quotes for unknown file types

Godot's default `'` / `"` string delimiters stayed on for files with no
language set up (`.md`, `.conf`, Untitled); apostrophes in prose opened
"strings" that hid fold arrows at random.

- [x] `LanguageDelimiters.configure` `_:` case clears string delimiters
      (Untitled docs now go through `configure` too).
- [x] Docs.

## 2026-10-13 — No duplicate quotes for known languages

- [x] `LanguageDelimiters.configure` clears string and comment delimiters
      before adding a language's own, so `.json` / `.nix` have no `'`
      and Save As doesn't add markers twice.
- [x] Docs.

## 2026-10-13 — Auto reload toggle

- [x] General: "Auto reload" tick (default on, pinnable). Off: a clean
      document changed on disk asks Reload / Keep mine. Keep mine marks
      it unsaved (disk text becomes the baseline) and won't ask again
      until the file changes again. Unsaved-edits dialog unchanged.
- [x] Docs.

## 2026-10-13 — Keep scroll and caret on reload and across sessions

- [x] Reload, toggle tabs/spaces and auto-indent keep scroll and caret
      (same line numbers, clamped).
- [x] Session saves each document's scroll and caret (`views`), also on
      quit. Applied when a document is first shown (Godot ignores scroll
      on a hidden `CodeEdit`); until then the saved view is kept as is.
      Old session files still load.
- [x] Docs.

## 2026-10-13 — Zoom code text

- [x] Input actions `zoom_in` (Ctrl + `+` / `=` / keypad +), `zoom_out`
      (Ctrl + `-` / keypad -), `zoom_reset` (Ctrl + 0).
- [x] Keys and Ctrl + wheel over the code editor change Theme → Code size
      by 1 (8–40, saved, shown live); reset goes back to `theme.tres`.
- [x] Docs.

## 2026-10-13 — Warn before opening non-text files

- [x] File picker (explorer and search) checks the first 8 KB for a NUL
      byte. If found: "<name> doesn't look like a text file. Open
      anyway?" with Open anyway / Cancel. Already-open files and session
      restore skip the check.
- [x] Docs.

## 2026-10-13 — Pinned category buttons toggle

- [x] A pinned category button closes Settings when its category is the
      only one open. Otherwise unchanged: opens Settings if closed, folds
      the other categories. Folding left as is on close.
- [x] Docs.

## 2026-10-13 — Filter bars for documents and settings

- [x] Documents: filter bar under the toolbar divider. Case-insensitive
      match on the full path (Unsaved list: on the name). Enter opens
      the first match, Esc clears.
- [x] Settings: filter bar on top. Rows in a `setting_row` group show if
      their text matches; a category shows if a row or its title
      matches, and unfolds. Clearing restores the folding from before.
- [x] Docs.

## 2026-10-13 — Keybinds in Settings

- [x] `KeybindSettings`: defaults from `project.godot`, one key per
      changed action saved to `user://keybinds.cfg`, applied to
      `InputMap`. Binding one of an action's default keys (or reset)
      brings back all its defaults.
- [x] Keybinds category (pinnable): row per action (save, find, zoom
      in / out / reset) with key button and reset. Click → "Press a
      key…", next combo binds, Esc cancels, bare modifiers ignored. A
      key used by another action is refused with a dim "X is used by Y"
      line.
- [x] Key buttons get a `KeyButton` theme variation (same field
      background and border as `OptionButton`).
- [x] Docs.

## 2026-10-13 — More rebindable actions

- [x] Actions `new_document` (Ctrl+N), `open_file` (Ctrl+O),
      `close_document` (Ctrl+W), `open_settings` (Ctrl+,),
      `toggle_indent` and `auto_indent` (unbound). Handled in
      `Sidebar._input` like the buttons; listed in Keybinds, unbound
      shows "Unbound".
- [x] Docs.

## 2026-10-14 — File info drawer

- [x] Click the Documents header to open / close a file info panel
      (location, last modified, size), remembered in
      `user://layout.cfg`. Theme variations `InfoIcon`, `TinyLabel`,
      `TinyIcon`. `SplitMemory` keeps other keys in `layout.cfg`.
- [x] Live Ln / total, Col and selection length from the active
      editor; disk facts refresh on switch and save / reload.
- [x] Docs.

## 2026-10-19 — Remember collapsed folders

- [x] `OpenFilesTree` keeps the collapsed folder paths in
      `user://layout.cfg` (`[open_files] collapsed`). Folders start
      collapsed if listed; collapse / expand updates the list and saves.
      `reveal()` expands the folders above the file. New
      `forget_closed(open_paths)` drops paths with no open file under
      them. `Sidebar.forget_closed_folders()` calls it with all open
      paths; `editor.gd` calls that right before `quit()`. Headless
      check (backs up `layout.cfg`): collapse, rebuild, filter, reveal,
      prune.
- [x] Docs.

## 2026-10-19 — Project tabs

- [x] `ProjectList` (plain data, pure functions) owned by
      `DocumentManager`: projects with name, paths, active path; which
      project owns a path; add / close project; name an unnamed project
      once from its first real file's folder. New files and Untitled docs
      go to the active project; opening a file already open elsewhere
      switches to that project. `session.json` stores the projects and
      the active one; an old session becomes one project named after its
      files' common folder. Headless check (backs up `session.json`).
- [x] `ProjectBar` under the Documents divider: one button per project
      showing the name's first letter (empty if unnamed), name as tooltip,
      active one highlighted. [+] first in the toolbar adds an empty
      project and switches to it. Click switches (tree shows only that
      project, its active file returns). Middle-click closes the project
      and its files with save prompts, Cancel stops; the last one leaves
      an empty project. Double-click renames.
- [x] Project buttons show the whole name, capped width with "…"
      (`ProjectButton` theme variation, outlined). Unnamed shows a dim
      "Untitled" placeholder (`UntitledProjectButton`). Filter moves to
      the bottom of the Documents view.
- [x] Docs.

## 2026-10-19 — Project right-click menu

- [x] Right-click a project button: menu with Rename (same inline field
      as double-click) and Close project (same as middle-click). Follows
      `PinBar.show_menu`. Double-click and middle-click stay.
- [x] Docs.

## 2026-10-19 — Rename field matches the button

- [x] `ProjectNameEdit` theme variation (10px font, `ProjectButton`
      padding and border, green border while editing, no minimum
      character width, `read_only` style too since Godot sizes from the
      larger of `normal` / `read_only`); the field takes the button's width.

## 2026-10-19 — Numpad keys and project shortcuts

- [x] `KeybindSettings` gives every bound key with a numpad twin (0–9,
      `+`, `-`, `*`, `/`, `.`, Enter) a second, hidden event for the
      numpad key; Keybinds shows only the main key. Pressing a numpad
      key while rebinding stores the main key. Ctrl+numpad 0 resets zoom.
- [x] Rebindable actions `next_project` (Ctrl+Tab) and
      `previous_project` (Ctrl+Shift+Tab), wrapping around; rows in
      Keybinds. Sidebar shortcuts now need exact modifiers (so
      Ctrl+Shift+Tab isn't also Ctrl+Tab).
- [x] Docs.

## 2026-10-19 — Bundled fallback fonts (fast load)

- [x] Add GNU Unifont 17.0.04 (`unifont.otf`, BMP) and Unifont Upper
      (`unifont_upper.otf`, planes 1+) to `standalone/fonts/` with their
      license (OFL 1.1 / GPL + font exception). `FontChoice.make()`
      builds the chain chosen font → DepartureMono Nerd → Unifont →
      Unifont Upper, with `allow_system_fallback` off on every font.
      Check: the 40 symbols from the slow dotfiles resolve to a bundled
      font; `style.css` open + frame drops from ~2.5 s to ~0.1 s; real
      session startup timed before / after (8.9 s → 1.3 s). Chain set
      in the fonts' import settings; `FontChoice.make()` only turns the
      search off on a chosen font.
- [x] Docs.

## 2026-10-20 — Syntax highlighting editor

- [x] `SyntaxSettings` (data, `user://syntax.cfg`): ordered blocks, each
      with extensions, a line comment and an optional block comment
      (start / end; C-like needs both) sharing one colour, `"` and `'`
      checkboxes sharing one string colour, and named keyword groups
      (keywords, colour; case-sensitive). Defaults = today's `gd`,
      `json`/`nix` and C-like setups. First block wins an extension;
      `clashes()` reports the later ones. `LanguageDelimiters` builds
      delimiters + one highlighter per document from it (numbers,
      symbols, functions, members stay global from the theme). Applied
      live to open documents. Headless check.
- [x] Syntax category in Settings (pinnable): foldable block per
      extension list, extensions field, comment start / end + colour,
      quote checkboxes + string colour, keyword groups (name, comma
      list, colour, delete), + group, + block, delete block, Reset to
      defaults. A clashing extension gets the Peach warning look and a
      dim "X is already used by …" line (`WarningLineEdit`). Colour
      pickers come from `ThemePanel.make_color_picker()`, now static.
- [x] Panel rework: header = fold arrow + extensions field (flat until
      focused), no separate title / Extensions row. Comments row with
      short fixed-width fields (line, block start / end) + colour;
      Strings row. Each group: swatch, name, delete, then a wrapping
      keyword box (`TextEdit`, grows to fit, comma list) drawn in the
      group's colour (exception added to `code_rules.md`). Group
      clashes: first group wins a keyword (applied too), later group's
      box turns Peach with "\"if\" is already in Control flow". Copy:
      "+ Add language", "+ Add group", "Reset to defaults".
- [x] Fixes from the MCP screenshot: icon glyphs were empty strings
      (now `\u` escapes), comment marker fields use `ShortLineEdit`
      (2-character minimum) so "Comments" fits.
- [x] Panel polish: "+ Add group" / "+ Add language" outlined
      (`OutlineButton`) and centred, Add language on its own line;
      "Reset to defaults" small (`TinyButton`, 10px) bottom right, no
      outline. Language headers on a lighter strip (`LanguageHeader`)
      with bold extensions (`LanguageNameEdit`).
- [x] Docs.

## 2026-10-21 — Syntax: numbers, symbols, functions, members per language

- [x] Data: each `SyntaxSettings` block gets `numbers` / `number_color`,
      `symbols` / `symbol_color`, `functions` / `function_color`,
      `members` / `member_color` (on, theme colours by default).
      `load()` and `set_blocks()` fill missing keys (older `syntax.cfg`).
      `LanguageDelimiters` reads them from the block; unchecked = the
      editor's plain text colour. Headless check.
- [x] Panel: four rows under Strings (`Numbers [x] ■` …) built by one
      helper, tooltip per label saying what it matches. No dimming of
      unchecked swatches. Headless check + screenshot.
- [ ] Docs.

## 2026-10-21 — Boxes: positioning rewrite, horizontal padding

Review answers: region search stays as is; TextServer is no help (only
shapes text, knows nothing about lines, folds or scroll); padding is
horizontal only (CodeEdit has no per-line gaps).

- [x] Positioning: one formula for wrap on and off via
      `get_scroll_pos_for_line` (fold- and wrap-aware, works off screen).
      x = text origin + indent columns × char width, float. Delete the
      wrap-mode branches, sentinel y values and visible-range fields.
      Headless check against `get_rect_at_line_column`
      (`addons/bocks/box_position_check.gd`): 60 failures on the old
      code (wrap off + fold put boxes 300px low; x drifted 1px per
      level from the rounded indent width), 0 after.
- [x] Horizontal padding: `expand_margin_left` 4px in the `Boxes` styleboxes
      (theme + plugin fallback `BOX_PADDING_LEFT`). Parser stores
      `Region.nest_height` (levels inside it); outer boxes step their
      right edge out `NEST_STEP` (6px) per level so they don't share the
      inner box's edge. Boxes ending on the same line still share a
      bottom edge (no vertical room). Headless check + screenshot.
- [x] Docs.

## 2026-10-21 — Fix: box right edge vs minimap and wrapping

Wrap off: boxes ran up to 14px into the minimap (limit was `size −
minimap`, missing CodeEdit's right margin and the box's own
`expand_margin_right`). Minimap off still subtracted its width. Wrap
on: boxes hugged the ragged end of wrapped rows.

- [x] Text edge = `size − right margin − minimap` (only when drawn), or
      the vertical scrollbar if that comes first (minimap off: text
      stops at the scrollbar); a box stops there including its right
      padding, minus `NEST_STEP` per box around it (parser stores
      `Region.depth`). A box holding a wrapped line reaches that limit.
      Headless check (8 failures before, 0 after) + screenshot.
- [x] Wrap off: no step in at the edge, nested boxes share it (the step
      cut through text there). Human partner's call.

## 2026-10-21 — Boxes: colours and corners in Settings

Global (not per extension). Alpha kept from the theme; the corner value
scales every corner by its ratio to the top-left one (code boxes keep
their double bottom-right corner). Padding stays out.

- [x] Four styles: theme `Boxes` style boxes `indent`, `brace`,
      `comment`, `pragma` (`code` copied to indent / brace, `region`
      renamed). Renderer picks the style by kind name; plugin fallbacks
      the same. Headless check.
- [x] `BoxStyles` (`standalone/box_styles.gd`, `user://box_styles.cfg`):
      border, fill, corners per kind; load + apply at startup, set,
      reset, reset all. Headless check.
- [x] Panel: under the checkboxes, a title per kind with Border ■ ↺,
      Fill ■ ↺, Corners [n] ↺; small "Reset to defaults" at the bottom.
      Rows in the settings filter, live in open documents. Headless
      check + screenshot.
      `BoxStylesPanel`, made by `RegionKindsPanel`. Comment boxes got the
      same faint fill as the others (was fully transparent, so the Fill
      picker showed nothing). A stylebox edit already redraws the boxes,
      so `BoxStyles` doesn't notify the theme.
- [x] Merge: each kind's checkbox is the title of its style block (no
      separate list, no "Styles" label). Tooltip on the checkbox names
      the extension it applies to, since colours are global. Headless
      check + screenshot.
- [x] Docs, close the "Box styles in Settings" open item.

## 2026-10-21 — Boxes: border colour from syntax

Per kind; border only; a plain-text first word keeps the set colour.
App: off by default. Godot plugin: on for indent and brace.

- [x] Renderer: a stylebox flagged "border from syntax" (meta on the
      stylebox) takes the highlighter's colour at the region's first
      word, theme alpha kept; plain text colour keeps the set border.
      Tinted copies cached per colour, cleared when the base changes.
      Plugin fallbacks: on for indent / brace. Headless check.
- [x] Settings: "Border from syntax" tick per kind block (greys out the
      Border picker), saved in `box_styles.cfg`, reset + reset all.
      Headless check.
- [x] Screenshot of the new row (Godot MCP was disconnected).
- [x] Docs.

## 2026-10-21 — Collapsible sidebar

Collapsed = only the toolbar, floating bottom-left over the editor at
the sidebar's width; the editor takes the full width.

- [x] Collapse button first in the toolbar (glyph flips) and a
      rebindable "Toggle sidebar" (Ctrl+B). Collapsed: nav panel hidden,
      `SidebarMargin` moved out of the split and placed bottom-left, re-placed on resize. Opening a view (Settings,
      Find, Open, a pinned category) expands first. Saved in
      `layout.cfg` `[sidebar] collapsed`. `Sidebar` signals,
      `StandaloneEditor` lays out. Headless check + screenshot.
      `top_level` didn't work: Godot 4.7's SplitContainer still lays
      out top_level children. Collapsed, `SidebarMargin` is reparented
      to `StandaloneEditor` (last child: drawn over the editor, clicked
      first) and back into the split on expand.
- [x] Screenshot owed: "Border from syntax" row.
- [x] Collapsed fixes: toolbar `z_index = 1` so the top_level edge
      fade doesn't cover it; editor gets the sidebar's 8px left margin.
- [x] Docs.

## 2026-10-22 — Sidebar side setting

"Sidebar on the right" toggle in Settings → General (`general.cfg`
`sidebar_right`, off by default). Nothing inside the panel is mirrored.

- [x] Setting + expanded layout: toggle in `GeneralPanel`, sides swap
      live in the split, outer margin moves, width kept. Headless check.
      Godot measures the offset from the sidebar's side (right: width
      = -offset), so a switch flips its sign; `SplitMemory.save()` now
      public to store it.
- [x] Collapsed on the right: toolbar bottom-right, editor gap on the
      right, switching while collapsed works. Extend the check.
- [x] Fix: with the sidebar on the right the editor lost its left gap;
      the code now always keeps 8px from the window's left edge.
- [x] Docs.

## 2026-10-22 — File info rows forced the sidebar wide

- [x] File info texts trim with … (only the location did), so a long
      date no longer holds the files view at 267px while the split says
      less; the width no longer jumps between views. Column text stays
      unstretched so the selection count sits beside it. Collapse check
      pins a narrow split so it catches this.

## 2026-10-22 — Warn on keywords that can't match

Godot's `CodeHighlighter` only matches words (letters, digits, `_`), so
`@export` never colours. Highlighting stays as is; the panel warns.

- [x] `SyntaxSettings.unmatchable_keywords()` + the Peach warning note
      under the keyword box, tooltip on the box. Headless check.
- [x] Docs.

## 2026-10-22 — Caret box highlight

The innermost box around the main caret (its first and last line
count) is drawn with a brighter "caret fill"; border unchanged.

- [x] Renderer: `innermost_region_at()`, caret box drawn with theme
      colour `Boxes/caret_fill` (plugin: white fallback), redraw on caret
      move only when the box changes. Headless check. `caret_changed`
      arrives later in the frame, the check waits one.
- [x] Settings: "Caret box" block in Boxes with a Fill row, saved in
      `box_styles.cfg`, reset + reset all. Headless check.
- [x] Tune the alpha in the app together: 0.04 kept.
- [x] Docs.

## 2026-10-22 — Fix: column info vanished

- [x] The column label kept the rows' "…" trimming, which let it shrink
      to 1px once unstretched. It now never trims. `file_info_check.gd`.

## 2026-10-27 — Remember code folds across sessions

Each file's folded lines are saved in the session with its view (caret,
scroll) and come back when the file is first shown. Folds are dropped
when the file changed outside the app (modified time differs), and not
written for a file with unsaved edits ("Don't Save" loses them).

- [x] `DocumentView` captures and restores folds (caret → folds →
      scroll). Reload and the indent tools keep folds too. Headless check.
- [x] Session stores each file's known `mtime`; restore drops folds on a
      mismatch; dirty files write no folds. Headless check (session.json
      backed up).
- [x] Docs.

## 2026-10-27 — Fullscreen

F11 toggles borderless fullscreen (`WINDOW_MODE_FULLSCREEN`), rebindable
in Keybinds. Not remembered across restarts, no button, no Esc exit.

- [x] `toggle_fullscreen` action (F11) in `project.godot` and
      `KeybindSettings.ACTIONS`, handled in `editor._input` beside
      save/zoom. Headless check; fullscreen itself tested in the app.
- [x] Docs.

## 2026-10-27 — Drag an Untitled doc into a folder to save it

Drag an entry from the Unsaved list onto a folder in the open files tree
(or onto a file: its folder), name it in a small dialog, it's saved there.

- [x] Drag from the Unsaved list (`set_drag_forwarding`), drop on the
      tree (folder, or file → its folder, built-in highlight),
      `untitled_dropped(id, dir)` up through `Sidebar`. Headless check.
- [x] Name dialog in `editor.gd`: empty focused field, Save disabled with
      a dim reason (empty, `/`, already exists), Enter saves, Esc
      cancels; switch to the doc, `save_as(dir/name)`. Pure
      `name_problem(dir, name)`, headless check; dialog tested in the app.
- [x] Drop outline in the accent colour (`Tree/colors/drop_position_color`).
- [x] Fix: white outline on hover from startup; drop flag set in
      `_can_drop_data` instead of `_ready`.
- [x] Docs.

## 2026-10-27 — Line guide

One vertical guide at a column (Godot's `line_length_guidelines`),
global, default 80, 0 = off. Colour: text RGB at low alpha. Wrapping
stays at the window edge.

- [x] `line_guide` in `GeneralSettings` (applied live), "Line guide"
      spin box (0–200) in General, `CodeEdit/colors/line_length_guideline_color`
      in the theme. Headless check; look tested in the app.
- [x] Docs.

## 2026-10-27 — Per-language font

Each Syntax language gets a Font row (top of the block): Default follows
the Theme code font. Font only, size and zoom stay global. Files with no
language keep the Theme code font.

- [x] `FontPicker` (dropdown + own Browse… dialog, system fonts read
      once) out of `ThemePanel`, which now uses it; the scene's
      `FontDialog` is gone. Headless check; Theme font rows re-checked
      in the app.
- [x] `font` key in `SyntaxSettings` blocks, Font row in each language,
      `LanguageDelimiters.configure()` sets / removes the font override.
      Exception in `code_rules.md`. Headless check.
- [x] Docs.

## 2026-10-27 — Settings categories open one at a time

Opening a category folds the others (Godot's `FoldableGroup`, the open
one can still close). A filter opens every match; clearing it restores
the rule. Opening scrolls the category's title to the top. Syntax
languages unchanged.

- [x] `FoldableGroup` (`allow_folding_all`) in `SettingsView`, filter
      takes categories out of it while active, scroll to the opened
      title. Headless check; scroll tested in the app.
- [x] Docs.

## 2026-10-27 — Boxes start under the header line

Indent, brace and pragma boxes start on the line after the one that
folds the region, at the leftmost of the lines they cover, width from
those lines only; closing lines (`}`, region end) stay inside. Folded
or one-line regions: the box holds the line itself. Comments unchanged.
The caret on the header still highlights its region (already so).
Shared renderer: the Godot plugin gets it too.

- [x] `RegionKind.boxes_first_line` (comment: true); renderer picks the
      box's first line, left edge and width from the covered lines.
      `box_position_check` updated (+ one-line, folded, brace close,
      comment), `caret_box_check` still passes.
- [x] Docs.

## 2026-10-30 — Regions & boxes performance

Groundwork for box animations: smooth resize, cheap redraws, targeted
reparses. Measured with headless benchmarks (5000 / 1500 lines): every
resize frame reparsed (+23-31 ms), every redraw did pixel math for all
regions (~50 ms at 5000 lines), every session document parsed twice on
open. Saved region cache dropped (parse-when-shown gets the same win).

- [x] T1 Measure startup: how much of it is parsing (no commit).
      Headless, real session (56 files, 6825 lines): ~2.6 s from
      `_ready` to settled. Parsing ~250 ms (every doc twice, ~125 ms
      each round). CodeEdits entering the tree (text shaping) ~760 ms.
      Per-open bookkeeping (save_session, sidebar, project signals)
      ~7 ms per file. Rest (~1.2 s) not broken down.
- [x] T2 Parse only when shown: guard in `update_finalized_regions()`,
      requests in one frame run once (no double parse on open).
      Renderer skips regions past the last line (a deferred parse can
      lag a text change). Session startup ~2.6 s → ~2.0 s, 1 of 56
      documents parsed. `parse_when_shown_check` added.
- [x] T3 Resize without reparsing: reparse on `v_scroll.changed` only
      when `get_folded_lines()` changed; renderer clears width cache on
      resize; dead `is_wrapped` / `wrap_count` deleted. New lines now
      wait for the debounce. Resize frame box overhead (1500 lines,
      headless, no draw) +23-31 ms → +0.3 ms. Check renamed
      `parse_trigger_check` (resize, fold, line edit, width cases).
- [x] T4 Redraw only visible boxes: regions sorted by start line, draw
      loop skips above `get_first_visible_line()`, stops below screen.
      Skip keeps the shown line above (folds skipped): its box can poke
      into the top margin. Drawn deepest first, as before. Redraw math
      at 5000 lines 53-73 ms → 0.3-1.6 ms. `box_position_check` compares
      drawn boxes with a walk over all regions (+ fold above screen).
- [x] T5 Line cache: `LineData` per line kept, `lines_edited_from`
      re-reads only edited lines + neighbours, multi-line comment state
      followed downward. Random-edit check vs fresh read.
      Edits splice nulls (read again at the next parse); a line under a
      re-read one is read again if it starts in another comment/string
      (`is_in_comment/is_in_string(line, 0)`). Fold / can-fold / hidden
      refreshed every parse (cheap, covers `#region` pairs), so no
      neighbour rule needed. `request_parse()` reads everything.
      5000 lines: typing 46 ms vs full 88 ms (full got slower: empty and
      hidden lines are read too); of the 46, ~38 ms is region building.
      `line_cache_check`: 300 random edits/folds vs fresh read, catches
      both a missing follow-through and a missing re-read.
- [x] T6 Leaner region building (if still significant) and stable
      `Region` identity across reparses.
      Body copies were ~1 ms, not the cost; the renderer re-sorting all
      regions after every parse was (~9.5 ms at 5000). Parser now lists
      regions in opening order (= by first line), renderer sort gone.
      A region opening on the same `LineData` with the same kind reuses
      its `Region` (`reset()`): typing above / inside keeps the box,
      editing its header line makes a new one. Typing parse 5000 lines
      46 → 36 ms, 1500 lines 13 → 10 ms. `line_cache_check` + order and
      identity cases.
- [x] T7 Docs (spread-over-frames parse recorded as a maybe).
      Lazy CodeEdits at startup recorded as an open question.

## 2026-10-30 — Resize: lay out only the shown document

Every resize frame resized (and with wrap on, re-wrapped) all open
CodeEdits, hidden ones too: they were anchored to a plain `Control`.
~200 ms per frame with a 56-file session, ~6.6 ms without. Containers
skip hidden children, like the Godot editor's script tabs.

- [x] `EditorArea` becomes a `MarginContainer` (no theme margins, stays
      edge to edge); anchors line in `_build_code_edit()` deleted.
      Headless with the session: resize ~200 → ~7 ms per frame, 0 hidden
      resizes; shown and switched-to documents fill the area.
- [x] Docs.

## 2026-10-30 — Faster startup, part 1

Measured with a 56-file session (headless): applying saved theme
values ~0.8-1.1 s (every slot write refreshed ~1700 controls), CodeEdits
entering the tree ~640 ms, language setup ~310 ms (system font list
read and a font built per CodeEdit), sidebar refresh + session save per
file ~330 ms. CodeEdits-on-first-show decided after T4.

- [x] T1 Quiet theme while applying: `ThemeValues._apply()` blocks the
      theme's signals while writing slots, one change at the end
      (nesting-safe, covers live Settings edits too).
      Startup (scene load included) ~2.3 s → ~1.7 s. One border change:
      13 theme changes → 1, reset all 90 → 1. `theme_values_check`.
- [x] T2 Batch the restore: no `save_session()` during
      `restore_session()`, once at the end; sidebar `_refresh()` at most
      once per frame.
      `OpenFilesTree._find()` returns null before the first deferred
      refresh built the tree (a switch reveals before it). Startup
      ~1.7 s → ~1.55 s (less than estimated: each switch still reveals).
      `restore_batch_check` (files listed, active selected, one save).
- [x] T3 Open order: add the CodeEdit to the (hidden) tree before
      setting its text, so its lines are shaped once (theme font) instead
      of twice (default font, then theme font). Replaces "shared fonts":
      measured no gain (4 of 56 files use a language font), reverted.
      Building 56 CodeEdits ~950 → ~320 ms; startup ~1.55 s → ~1.1 s.
      `open_file_check` (text, not dirty, no undo, tabs / spaces).
- [x] T4 Measure startup again (no commit), decide on CodeEdits only
      when first shown.
      ~1.0 s headless: scene load 225 ms, `_ready` with no files 261 ms
      (Settings UI, the Boxes category ~120 ms of it), 56 CodeEdits
      330 ms, per-file signals ~36 ms, frame after the restore 171 ms
      (sidebar rebuild, parse, views; not broken down). CodeEdits only
      when first shown would save ~0.3 s.
- [x] T5 Docs.

## 2026-10-30 — Animated caret box

The box around the caret fades in (fill to the caret fill, border alpha
up to "Border alpha", default 80%) and fades out; moving between boxes
crossfades. Timing fixed in constants (in 0.2 s, out 0.35 s, ease-out; first
built at 0.12 / 0.2, slowed after trying it).
Godot plugin gets it too (built-in values).

- [x] T1 Renderer: highlight weight per box driven by Tweens, crossfade,
      blended private stylebox (fill → caret fill, border alpha → theme
      constant `Boxes/caret_border_alpha` or `CARET_BORDER_ALPHA` 80).
      `caret_box_check` extended.
      Named like the fill: `CARET_BORDER_ALPHA` is the theme constant's
      name, `CARET_BORDER_ALPHA_FALLBACK` the 80. A fade starts from the
      current weight; a box faded out, or gone after a reparse, is
      forgotten. `_with_caret_fill()` replaced by `_caret_style()`.
- [x] T2 Settings: "Border alpha" row in the Caret box block, saved in
      `box_styles.cfg`, set on the theme in memory only.
      `box_styles_check` extended.
      Default is always `CARET_BORDER_ALPHA_FALLBACK` (80), not read from
      the theme: the app writes the value there itself, so a later
      `BoxStyles` would take the saved value for the default.
- [x] T3 Docs.

## 2026-11-04 — Line guide toggle and alpha

Show/hide the guide in General (column remembered while hidden), and its
alpha in Theme (colour still follows Text). No width: Godot draws it 1px
with no theme knob. Standalone only.

- [x] T1 `line_guide_visible` toggle in General (default on, pinnable);
      spin box label "Line guide column", 0 still hides.
      `line_guide_check` extended.
- [x] T2 "Line guide alpha" Theme row (0–100 %, default 10); theme colour
      slots keep their current alpha so changing Text keeps it.
      Check script for it.
- [x] T3 Docs.

## 2026-11-04 — Box alphas

Fill alpha and Border alpha rows per region kind, Fill alpha for the
caret box. Percent, 0.1 steps (fills sit at 0.8 %); caret Border alpha
stays whole percents. Defaults from `theme.tres`. A colour pick keeps the
alpha set.

- [x] T1 Kind blocks: Border alpha and Fill alpha rows, saved in
      `box_styles.cfg`, in Reset to defaults. `box_styles_check` extended.
- [x] T2 Caret box: Fill alpha row. `box_styles_check` extended.
- [x] T3 Docs.

## 2026-11-04 — Include header

Per kind tick in Boxes: the box holds its header line too, starting at
the header's indent. Comments always do (no tick). Godot plugin: on for
every kind.

- [x] T1 Renderer: `box_header` meta on the kind's stylebox, read by
      `box_first_index`; plugin's built-in styleboxes have it on.
      `box_position_check` extended.
- [x] T2 Settings: "Include header" tick per kind but comment, saved in
      `box_styles.cfg`, in Reset to defaults. `box_styles_check` extended.
- [x] T3 Docs.

## 2026-11-04 — Boxes follow every editor change

Boxes read the editor's layout when `resized` fires, before CodeEdit has
placed its scrollbar, so they lag one resize behind (a first show clips
them to nothing). Settings toggles and zoom don't tell them at all.

- [x] T1 `_draw()` reads the editor's layout itself. `box_resize_check`:
      hidden → shown, shrink, grow, with real regions.
- [x] T2 On the CodeEdit's `draw`, redraw only when a layout snapshot
      changed (size, scrollbar, minimap, gutters, line height, char
      width, scroll, wrap); width cache cleared when line widths can
      change. Check: minimap, font size, fold update the boxes; a caret
      blink doesn't redraw them.
- [x] T3 Folds in short files: the parser noticed folds only through the
      scrollbar range, which a file that fits on screen doesn't have. It
      now checks on the CodeEdit's `draw`, folded lines only read when the
      visible line count changed. `parse_trigger_check` extended.
- [x] T4 Docs.

## 2026-11-04 — Sub-fold memory

Godot forgets a fold once its parent folds: unfolding the parent shows
it open, and the session saves only the parent. A per-document list of
the lines folded keeps them (VS Code's behaviour). Standalone only.

- [x] T1 `FoldMemory` (child of each CodeEdit): remembers folds, hidden
      ones too; unfolding a parent folds its remembered children again
      (not one holding the caret, which is forgotten); drops lines that
      can't fold; shifts with line edits. `fold_memory_check`.
- [x] T2 Session: `DocumentView` saves the remembered list, restores
      innermost first. `document_view_check` extended.
- [x] T3 Docs.

## 2026-11-04 — Folded pragma boxes hidden

A folded `#region` draws no box, only an unfolded one does. The caret on
it highlights the box around it. Godot plugin too.

- [x] T1 `RegionKind.boxes_when_folded` (off for pragma); renderer skips
      those boxes, caret highlight goes to the innermost drawn box.
      `caret_box_check` extended.
- [x] T2 Docs.

## 2026-11-04 — Fold at the bottom

Scrolled to the very bottom, a fold makes CodeEdit clamp its scrollbar
but keep drawing the text from the old top line (text past the end),
while the boxes follow the scrollbar: they sit lines below the text.
Re-setting the scroll to its own value re-syncs CodeEdit. Godot plugin
too.

- [x] T1 Renderer re-syncs the scroll when the top line and scrollbar
      disagree after a layout change. `box_position_check` extended.
- [x] T2 Docs.

## 2026-11-04 — Sidebar slide

Collapse / expand animate: the editor's edge glides between the
sidebar's edge and the window gap while the panel fades (0.3 s,
ease-out, constants). The sidebar floats at full height meanwhile.
Reversible mid-way; startup restores without a slide; mirrored on the
right.

- [x] T1 Slide in `editor.gd` (`_start_slide` / `_apply_slide` /
      `_finish_slide`). `sidebar_collapse_check` extended (halfway,
      reverse, right side, startup); `sidebar_side_check` waits for the
      slide.
- [x] T1b Scroll edge fades fade with their panel (`EdgeFade` is
      top_level, so it takes its target's alpha); slide 0.2 → 0.3 s.
- [x] T2 Docs.

## 2026-11-04 — File info reveal

Opening / closing the file info panel animates: its height grows from 0
while its rows fade in (0.3 s, ease-out, its own constant), the tree
below slides with it. Reversible mid-way; startup restores without it.

- [x] T1 `FileInfoPanel` becomes a clipping `Container` around a rows
      box (`InfoRows` type variation, separation 4), min height scaled by
      the reveal. `file_info_check` extended (halfway, end, reverse,
      startup).
- [x] T2 Docs.

## 2026-11-04 — Reveal everywhere

The info panel's grow + fade becomes a reusable `Reveal` container, used
by the Syntax languages (both ways) and the Settings categories (opening
only: `FoldableContainer` hides its content the moment it folds).

- [x] T1 `Reveal` (clips one child, height × progress, fades it, slide /
      set_open_now) out of `FileInfoPanel`, which goes back to a rows
      box inside one. `reveal_check`; `file_info_check` updated.
- [x] T2 Syntax languages: body built on first open inside a `Reveal`;
      the fold button slides it instead of rebuilding the panel. Check.
- [x] T3 Settings categories: content inside a `Reveal`, opening grows
      it (not while filtering), the title scrolls to the top once open.
      Check.
- [x] T3b Closing animates too (human partner, after seeing it): own
      `Foldable` (title Button + `Reveal`, same names as
      `FoldableContainer`: title, folded, folding_changed, expand, fold)
      replaces the 6 categories; one-open-at-a-time moves to
      `SettingsView`; `Reveal.hide_when_closed` goes. Checks updated.
- [x] T3c Squish: a pressed title shrinks to 97 % and springs back
      (0.15 s) on the category titles, the Syntax language headers and
      the file name. Check.
- [x] T4 Docs.

## 2026-11-04 — View transitions

Changing sidebar view (Documents, Open, Settings, Find & Replace) fades
through with a nudge: the old header + view fade out drifting 12px back,
the new ones fade in from 12px ahead (into a view: right to left; back to
Documents: the reverse). 0.12 s out + 0.18 s in, constants. A switch
mid-way finishes the current one at once, then starts.

- [x] T1 `ViewSwap` (fade + nudge, input off while fading out, offset
      re-applied after the parent's layout); sidebar keeps `_shown_view`
      instead of reading `visible`. `view_swap_check`; sidebar checks.
- [x] T2 Docs.

## 2026-11-04 — Tree folders fade

Opening a folder in Open files or the File explorer fades its rows in
(0.15 s); closing fades them out (0.1 s), then collapses. Only the text
alpha moves (a Tree draws its own rows), rows below still jump. Rows keep
their own colour (unsaved). `reveal()` fades too, nested opens as one.

- [x] T1 `TreeFade` (handed a Tree, listens to item_collapsed, keeps row
      colours, toggling mid-fade finishes the current one). Check.
- [x] T2 Open files: clicks + reveal; collapsed memory still right. Check.
- [x] T3 File explorer: clicks + reveal, filled before the fade. Check.
- [x] T4 Docs.

## 2026-11-04 — Slower sidebar slide

Collapse / expand felt fast and snappy (0.3 s ease-out: most of the
move in the first ~0.1 s). Now 0.5 s ease-in-out sine, fade still in
step with the editor's edge. Tried 0.6 s in the app, settled on 0.5 s.

- [x] T1 `SIDEBAR_SLIDE_SECONDS` 0.5, sine in-out; sidebar checks; docs.

## 2026-11-04 — Document fade

A newly shown document (switch, open, close of the active one, project
switch) fades in from transparent, 0.2 s ease-out sine; the old one
disappears at once. Startup: only the active one fades. Empty project:
documents still hide instantly.

- [x] T1 Fade in `editor.gd` `_on_document_switched` (only when the
      document changed; a switch mid-fade puts the old one back).
      `document_fade_check`.
- [x] T2 Docs.

## 2026-11-04 — App fade-in

After the splash the whole app fades in (0.6 s ease-out sine), started
two frames late so the slow startup frames don't eat it. Splash has no
logo; splash and clear colour are the app background (#282828), so it
reads as one fade. The document fade skips startup.

- [x] T1 `project.godot`: splash image off, splash + clear colour #282828.
- [x] T2 App fade in `editor.gd`; document fade skips startup;
      `document_fade_check` updated.
- [x] T3 Docs.

## 2026-11-04 — Bottom bar: shorter, press squish

The bottom bar (collapse, pins, settings) goes from 50 to 30px: its own
`ToolsPanel` / `ToolsBarButton` theme variations, vertical padding cut
(panel 10 → 4, buttons 4 → 0), icons unchanged. Pressing one of its
buttons squishes it to 85 % and back (`Squish`, 0.15 s).

- [x] T1 Height: variations in the theme, used by the collapse /
      settings buttons and the pin buttons. `tools_bar_check`.
- [x] T2 `Squish.play` optional scale; every bottom-bar button squishes
      to 85 %. Check.
- [x] T3 Docs.

## 2026-11-04 — Every button squishes

Every pressed button in the app squishes (not checkboxes / toggles).
Size-based: ~8px narrower, capped at 85 % (icon 85 %, bottom bar ~85 %,
300px title 97 %). One global hook (`Squish.watch`) instead of wiring
each place; a `no_squish` meta for a button whose owner squishes
something else (the Syntax header's fold button: the strip squishes).

- [x] T1 `Squish.scale_for` + `watch`, editor hooks it once; Foldable /
      PinBar hooks removed; `squish_check`, `tools_bar_check` updated.
- [x] T2 Docs.

## 2026-11-04 — Project buttons squish

They didn't: a switch (on mouse down) rebuilt every project button, so
the clicked one was gone before its `pressed` (mouse up). Now only a new
list of names rebuilds; a switch moves the highlight. A `ButtonGroup`
keeps the active one pressed when clicked again.

- [x] T1 `ProjectBar.show_projects` rebuilds only on new names;
      `ButtonGroup`. `project_bar_check`.
- [x] T2 Docs.

## 2026-11-04 — File header swap

A new active document fades the file name + info panel through like a
view (`ViewSwap`, always forward). Off screen or while a view swap fades
the header: updated at once. Filled at the swap point with the newest
document (name, rows, live caret / size tracking).

- [x] T1 Second `ViewSwap` in `sidebar.gd`; `set_active_editor` only
      stores, the header follows from `reveal()`. `file_header_swap_check`.
- [x] T2 Docs.

## 2026-11-04 — Animation standards, documents swap

A standard per kind of change (content, buttons, hover TBD, sections,
tree folders, sidebar collapse, app start) in `code_rules.md`. Content
changes use `ViewSwap`, so documents now fade through like a view (0.3
s, forward; keys typed during the 0.12 s fade-out are dropped).

- [x] T1 "Animation standards" in `code_rules.md`.
- [x] T2 Documents swap with `ViewSwap` in `editor.gd` (old shown again,
      focus off it, onto the new one at the swap point; close: fade-in
      only; empty project / startup: none). `document_swap_check`.
- [x] T3 Docs.

## 2026-11-04 — Hover standard

Hover lifts anything clickable: a lighter shade (115 %) and a little
bigger (~4px, at most 105 %), 0.1 s in / 0.15 s out. Buttons keep their
background / outline hover on top; checkboxes lift too; clickable text
just lifts; tree / list rows keep their row tint (can't lift per row).
Never a pointing-hand cursor: the cue comes from the app. Hover and
press are one component (`Squish` → `PointerFeel`), scales multiplied.

- [x] T1 `PointerFeel` (hover lift + press squish, one object per
      control); `watch` lifts all buttons; `attach_text` for the file
      name, its hand cursor gone. `pointer_feel_check`; bar checks.
- [x] T2 Docs + the standards table.

## 2026-11-07 — Settings as pages

Settings stops being an accordion. A list of pages (glyph + name, no
border / background, lift + squish); a click swaps to that page
(`ViewSwap`, forward; back reverses), the header showing ← and the page
title. Esc: clears the search, else page → list, else closes. The gear
closes from anywhere. Settings reopens on the last page (this run only).
Tools: a "Tools" heading over a row of icon buttons at the bottom of the
list. Pins kept; a pinned page opens it, again while it's shown closes
Settings. Search: one flat list `name · Page` across all pages; a click
opens the page, scrolls to the setting and flashes it; a tool runs.

- [x] T1 Page list + pages: navigation, ← / Esc, `ViewSwap`, last page
      kept, pins open pages. Accordion code gone; check rewritten.
- [x] T2 Tools as a bottom icon row, pins kept. `tools_bar_check`.
- [x] T3 Global search: flat list, jump + flash.
- [x] T4 Docs: `features.md`, `open_items.md`, `code_rules.md`.

## 2026-11-07 — Search highlight holds

The flash on a jumped-to setting was too quick to catch. The row now
lights up (160 %) and stays lit until the next click anywhere, then
fades back (0.3 s). Leaving the page, a new search or closing Settings
clears it too.

- [x] T1 `SettingsView` highlight held until a click; check updated.
- [x] T2 Docs.

## 2026-11-07 — Tools page

The Tools heading becomes a page row (glyph + "Tools", lift + squish)
still at the bottom over the icon row. It opens a Tools page: one row
per tool (glyph + name), a click runs it, right-click pins it (the same
pin as its icon). The page is pinnable ("tools", the old pin comes
back) and found by search like any page. The icon row stays.

- [x] T1 Tools page built from the icon row; heading = its page button.
      Check updated.
- [x] T2 Docs.
- [x] Fix: the Tools page glyph was written empty (Nerd glyph lost in
      the scene edit); wrench U+F0AD back, the check asserts it.

## 2026-11-07 — Toolbar on top

A General tick "Toolbar on top" (default off, live, `general.cfg`,
pinnable), like "Sidebar on the right". On: the ToolsBar sits at the top
of the sidebar, above the file name; collapsed, it floats in the top
corner and the editor moves down by the bar's height so no code is
hidden. The collapse slide anchors at the top. The Settings tools row
is unchanged.

- [x] T1 `toolbar_top` setting + tick; sidebar moves its bar; editor
      places the collapsed bar on top and adds the top gap. Check.
- [x] T2 Docs.

## 2026-11-07 — Collapsed bar never covers code; fixes

Collapsed, the editor makes room for the floating bar on whichever side
it is (top or bottom), sliding with the collapse; a bar that wraps to a
second row while collapsed grows the gap too. "Sidebar on the right"
gets its real glyph (md-page_layout_sidebar_right). The file header
swap check expands the sidebar first (it failed on a saved collapsed
one).

- [x] T1 Editor gap on the bar's side, top or bottom; follows the bar's
      height. Checks updated.
- [x] T2 Sidebar-right glyph; `file_header_swap_check` expands first.
- [x] T3 Docs.

## 2026-11-07 — Tools bar check: font-independent height

`tools_bar_check` wanted exactly 30px: true only with the human
partner's saved UI font (size 17); defaults give 29px (and
`theme_values_check` resets to defaults earlier in a full run).

- [x] Accept 28–32px.

## 2026-11-07 — Info strip beside the collapsed toolbar

Collapsed, the band the editor freed beside the toolbar shows the file
name (header style: big extension, dot, name) and Ln / Col / Sel (info
panel pairs), right next to the bar, on its row (top or bottom, left or
right). Live with the caret; fades through on a new document; unsaved
colours the name; fades in when collapsed, out when expanding. Reuses
`CurrentFileLabel` (now its own scene) and the panel's pair builder.

- [x] T1 `current_file_label.tscn`; `FileInfoPanel.add_pair` /
      `caret_texts` static; `InfoStrip`; editor places and fades it.
      `info_strip_check`.
- [x] T2 Docs.

## 2026-11-07 — Info strip layout

The name showed only the extension and dot (a trimming label in a
non-expanding slot shrinks to nothing). The name centres vertically on
the row; the groups (name, Ln, Col, Sel) spread over the whole row,
re-spacing on resize and when Sel shows / hides. The strip's fade goes
in the standards table.

- [x] T1 Name never trims; centred; groups spread with spacers. Check.
- [x] T2 Docs + standards row.

## 2026-11-07 — Info strip: stops at the minimap, details on click

The strip ends 8px before the active document's minimap (or the code's
edge with the minimap off), following resizes, switches and minimap
changes. Ln / Col / Sel start hidden; clicking the name (lifts and
squishes like the header's) shows / hides them with the strip fade.
Own state, saved in `layout.cfg` (`[info_strip] open`, default off).

- [x] T1 Strip end at the minimap. Check.
- [x] T2 Details toggled by the name, saved. Check.
- [x] T3 Docs.

## 2026-11-07 — Info strip: smaller name

The strip's name was the header's size (default text size), too big
for the toolbar's row. A theme variation `InfoStripName` at 14 (so it
follows "Small text size"); the extension and dot re-line up with it.

- [x] T1 `InfoStripName`; `CurrentFileLabel` re-aligns when the name's
      theme changes. Check: smaller, fits the row, re-aligned.
- [x] T2 Docs.

## 2026-11-07 — Info strip: name 16, details tiny

Human partner: the name a bit bigger, Ln / Col / Sel much smaller, the
extension as is. `InfoStripName` 14 → 16 (fixed: no size setting uses
16); the details take the panel's tiny styles (`TinyIcon` /
`TinyLabel`, 10).

- [x] T1 Sizes; check updated.
- [x] T2 Docs.

## 2026-11-07 — Sharp text when scaled (MSDF fonts)

Hovered / pressed buttons scale (`PointerFeel`), which stretched the
text's glyph images (rasterised at the font size, Nearest filter):
blurry and warping while animating. Fonts are now drawn from
multichannel signed distance fields, sharp at any scale. Spiked and
confirmed by the human partner in the app.

- [x] T1 MSDF on the bundled fonts' imports and on `FontChoice` fonts;
      check.
- [x] T2 Docs (code rule for new fonts).

## 2026-11-07 — Tools: Fold all, Unfold all, Strip trailing spaces

Three new tools on the active document, like the others: an icon in
the Settings tools row, a row on the Tools page, pinnable, found by
search, rebindable (unbound by default). Fold / unfold all are two
tools (human partner). Unfold all also clears FoldMemory, or children
hidden under a parent would fold again. Strip removes spaces and tabs at
line ends everywhere (Markdown hard breaks too, human partner), one undo
step, caret kept, no edit when clean.

- [x] T1 Actions in `project.godot`, buttons + pins, sidebar signals and
      shortcuts, `DocumentManager` actions. `document_tools_check`.
- [x] T2 Docs.

## 2026-11-07 — Go to line

A popup over the editor (human partner chose it over a section in the
Find view): Ctrl+G (rebindable) or the new tool opens it at the top
centre of the code; a field "Line 12 of 340 · line[:column]"; Enter
jumps (past the end: last line) and closes; Esc / a click outside
closes; focus back to the code; not a number: warning style. No fade (a
popup is a window).

- [x] T1 `GoToLinePopup` (pure `parse`), editor opens it, tool + pin,
      `go_to_line` action (Ctrl+G). Check.
- [x] T2 Docs.

## 2026-11-07 — Word count in the info panel

The size row gets a tiny word count (`1,204 words`), counted 80 ms after
typing pauses; a word is anything between whitespace. While selecting,
`Sel 25 · 4 words`. The collapsed-bar strip is unchanged.

- [x] T1 `FileInfoPanel`: pure `word_count`, words pair, delayed count,
      selection words. `file_info_check`.
- [x] T2 Docs.

## 2026-11-07 — Word count in the info strip

The strip's details get the word count too (tiny, between Col and Sel),
counted after the same typing pause; its Sel shows the selection's
words like the panel's. `caret_texts` now builds "Sel 25 · 4 words",
shared by both.

- [x] T1 Words group in `InfoStrip`, selection words via `caret_texts`.
      Checks.
- [x] T2 Docs.

## 2026-11-07 — Print (to the browser's print dialog)

Godot can't print and no printer is set up; the human partner mostly
wants PDFs. A Print button beside Save (and Ctrl+P, rebindable) writes
the active document to `user://print/<name>.html` in the app's look
(background, text and syntax colours, line numbers, code font and size)
and opens it in the browser, which opens its print dialog (preview,
printer, Save as PDF). Boxes aren't printed; folds print open.

- [x] T1 `PrintPage` (HTML from a CodeEdit), button + action, editor
      writes and opens it. Check.
- [x] T2 Docs.

## 2026-11-07 — Light print page by default

Printing defaults to a white page (human partner); a General tick "Dark
print page" (default off) brings the app's dark look back. On white,
each colour (text, syntax, line numbers) keeps its hue but is darkened
to at most 45 % lightness (OKHSL), or the light theme colours would be
nearly invisible.

- [x] T1 `print_dark` setting + tick; `PrintPage.html(..., dark)`
      with paper colours. Check.
- [x] T2 Docs.

## 2026-11-07 — AnimatedTree (folder projects, piece 1)

A tree of real Controls: folders slide open / closed like `Reveal`
(rows below slide), rows lift / squish like buttons. Nothing in the app
uses it yet. Design: `docs/superpowers/specs/2026-11-07-folder-projects-design.md`,
plan: `docs/superpowers/plans/2026-11-07-animated-tree.md`.

- [x] T1 Rows, folders open / close, add / remove. Check.
- [x] T2 Selection, clicks, keyboard. Check.
- [x] T3 Icons, label styles, reveal, drop target, edge fade. Check.
- [x] T4 Click-test demo (deleted after), docs.

## 2026-11-07 — Folder projects (piece 2)

Projects rooted at a folder: the whole folder in an `AnimatedTree`,
live, per-project hidden-file / extension filters, files open on click.
Plan: `docs/superpowers/plans/2026-11-07-folder-projects.md`.

- [x] T1 Folder project data, routing, session. Checks.
- [x] T2 FolderPanel: listing, filters, open files, clicks. Check.
- [x] T3 FolderPanel: live updates. Check.
- [x] T4 Wiring: New project+, folder pick, sidebar, project menu. Checks.
- [x] T5 Filter bar searches the whole folder. Check.
- [x] T6 Click-test, docs.

## 2026-11-07 — Open files tree on AnimatedTree (piece 3)

The open files tree draws with `AnimatedTree` and keeps its behaviour;
opening / closing a file slides its row, the filter stays instant.
Plan: `docs/superpowers/plans/2026-11-07-open-files-animated-tree.md`.

- [x] T1 OpenFilesTree on AnimatedTree (instant updates). Checks.
- [x] T2 Rows slide in / out on open / close. Checks.
- [x] T3 Click-test, docs.

## 2026-11-07 — Folder project buttons look different

A folder glyph before the name; the tooltip is the folder. (Blue text
tried first, dropped.)

- [x] T1 Glyph, tooltip. Check.

## 2026-11-07 — File explorer on AnimatedTree (piece 4)

The Open view's explorer draws with `AnimatedTree`; big folders show
300 entries and a "more" row; `TreeFade` goes.
Plan: `docs/superpowers/plans/2026-11-07-file-explorer-animated-tree.md`.

- [x] T1 AnimatedTree fast enough for big folders. Check.
- [x] T2 FileExplorer on AnimatedTree, paged. Checks.
- [x] T3 Click-test, docs (written with the next section's).

## 2026-11-07 — Tree rows like the header; Open view home / root / hidden

Every tree shows a file as `EXT name` (bold capital extension in an
icon-sized column); the Open view starts at home, with a home ↔ `/`
toggle and a Hidden tick; its "more" row is a hint (⋯, small text).
Plan: `docs/superpowers/plans/2026-11-07-tree-rows-and-open-view.md`.

- [x] T1 Rows show `EXT name`; hint rows. Checks.
- [x] T2 Open view: home root, root toggle, Hidden tick. Checks.
- [x] T3 Click-test, docs (also piece 4's).

## 2026-11-07 — Extension column follows font changes

The column's width was measured once; a new app font or extension font
size kept the old width. Now measured per font (and its base font) and
size, still shared by every row.

- [x] T1 `TreeRow._column_width()` keyed by font, base font, size. Check.

## 2026-11-07 — Open view: reveal deep in a huge folder without freezing

Revealing the active file near the end of a huge folder loaded every
page before it (~1 s per 2,000 rows). Now the folder opens on the
file's page, with an "N earlier — click to load" hint row on top.

- [x] T1 `FileExplorer` keeps a window per folder (listing + [start,
      end)); earlier / more hint rows; reveal jumps to the page. Check.

## 2026-11-07 — Collapsed sidebar: a toolbar button opens its view

Collapsed with Settings last shown, pressing Settings expanded onto
Documents (it toggled Settings off). Now, collapsed, a view button or a
pinned page always opens what was clicked; only the collapse button /
shortcut brings back what was last shown.

- [x] T1 `_toggle_view` and `_on_page_requested` open, never close,
      while collapsed; a pin also expands. Check.

## 2026-11-07 — Save as

Right-click Save: Save / Save as…; Ctrl+Shift+S. Godot's FileDialog,
started at the file. Plan: `docs/superpowers/plans/2026-11-07-save-as.md`.

- [x] T1 Save button menu, `save_as` action + keybind, exact Save match. Check.
- [x] T2 Editor Save as: dialog at the file, refuse an open path, same
      path saves. Check.
- [x] T3 Untitled save onto an open path refused too (same notice); click-test, docs.
- [x] T4 Saving onto a file open in another tab replaces that tab (asked
      first when it has unsaved edits) instead of refusing. Check.

## 2026-11-07 — File actions in the folder panel

Right-click in a folder project: Cut, Copy, Paste, Duplicate, Rename…,
Set extension…, Close, Delete… (confirmed, to the trash). Open-files
tree: Close. Plan: `docs/superpowers/plans/2026-11-07-file-actions.md`.

- [x] T1 `FileOps`: copy names, paste plan, copy tree, trash. Check.
- [x] T2 `DocumentManager.move_document` (files and folders, no switch). Check.
- [x] T3 Right-click menus (folder panel full, open-files tree Close). Check.
- [x] T4 Wiring and dialogs (delete confirm, Rename, Set extension). Check.
- [x] T5 Click-test, docs.

## 2026-11-07 — File action keys

While the folder panel has focus: Ctrl+X / C / V, Ctrl+D Duplicate, F2
Rename, Delete (still confirmed). Rebindable in Keybinds; the menu
shows the keys. Keys follow the menu's greying; Paste with no clicked
row lands in the last selected row (its folder for a file), or the root.

- [x] T1 Input actions, Keybinds rows, panel key handling, keys in the menu. Check.
- [x] T2 Click-test, docs.

## 2026-11-07 — Templates

Save menu: Save as template… New button right-click: new document from
a template, delete one, open the folder. Plan:
`docs/superpowers/plans/2026-11-07-templates.md`.

- [x] T1 `Templates` store; `new_document(text, extension)`; Save suggests the Untitled name. Check.
- [x] T2 Save as template (name dialog, replace confirm). Check.
- [x] T3 New button menu (templates, delete submenu, open folder). Check.
- [x] T4 Click-test (trash fix: `FileOps.trash` globalizes user:// paths), docs.

## 2026-11-08 — Files that aren't UTF-8

A non-UTF-8 file opens with a notice in the info panel; saving it in
place asks first. A UTF-8 BOM is kept. Plan:
`docs/superpowers/plans/2026-11-08-not-utf8.md`.

- [x] T1 `TextEncoding` (read / write, BOM, damaged count); `DocumentManager` uses it. Check.
- [x] T2 Ask before saving in place; info panel line (+ a mark on the file name). Check.
- [x] T3 Click-test (fixes: the panel row showed no text, the mark sits by the name; text at 12), docs.

## 2026-11-08 — Not-UTF-8 mark in the info strip

The collapsed sidebar's info strip gets the same mark after the name.

- [x] T1 `InfoStrip.set_warning`; the editor keeps it current; docs. Check.

## 2026-11-08 — Outline pane

A pane under the documents tree lists the active file's signals,
properties, methods and containers (GDScript, QML, Python, Markdown,
shell, cfg; block fallback); click jumps there. Plan:
`docs/superpowers/plans/2026-11-08-outline.md`.

- [x] T1 `Outline` (pure: languages, fallback, sort, row keys). Check.
- [x] T2 `OutlinePane` (tree, stable rows, jump, A→Z, empty); `AnimatedTree.toggle_on_arrow_only`; `SplitMemory.section`. Check.
- [x] T3 In the sidebar (split under the files, editor wiring). Check.
- [x] T4 Click-test (fallback: a header that is only `{` is named after the line above), docs.

## 2026-11-08 — Outline: own panel, filter, fold-proof fallback

The outline gets its own panel under the main one (hidden on other
views), a filter bar, and a fallback that reads indentation instead of
the box regions. Plan: `docs/superpowers/plans/2026-11-08-outline-panel.md`.

- [x] T1 `Outline`: indent fallback (replaces `from_regions`), `filtered()`. Check.
- [x] T2 `OutlinePane` filter bar (Enter jumps, Esc clears, kept across files). Check.
- [x] T3 Own panel in the sidebar (split between panels, hidden on other views / collapsed). Check.
- [x] T4 Click-test, docs.

## 2026-11-08 — Outline fallback: tab width, bracket names past comments

- [x] T1 Tabs count as the editor's indent size; a lone `{` is named after the previous code line (comments skipped). Check, docs.
- [x] T2 A nameless bracket (JSON's outer `{`) gets no row; `*` / `--` count as comments only on their own. Check, docs.
- [x] T3 GNU-style braces: one row each (already true since T2's nameless brackets; check added), docs.
- [x] T4 `* item` bullet lists are text: `*` lines are comments only inside `/* */` (block tracked). Check, docs.
- [x] T5 "No matches" when the filter hides every row ("Nothing to outline" when there are none). Check, docs.

## 2026-11-08 — Outline: region rows, show/hide toggle

Region tags (`#+ Name`, Godot glues tag to marker) list as rows in their own group at the top of
every file type (nested region in region, members not under them); a
Documents toolbar icon hides / shows the outline panel, saved in
`layout.cfg` `[outline] visible`.

- [x] T1 Region rows: Godot's region check, own glyph, filter / A→Z, nameless → "Region", no Markdown heading duplicate. Check.
- [x] T2 Toolbar toggle (lit while shown; fades; remembered; still hidden on other views / collapsed). Check.
- [x] T3 Click-test, docs (`features.md`, `open_items.md`).

## 2026-11-08 — Sidebar collapse icon: not directional

- [x] T1 Collapse button shows bars (``) collapsed and expanded, instead of « / ». Docs.

## 2026-11-08 — Outline regions / toggle: review fixes

- [x] T1 `outline_sidebar_check` starts from a clean `layout.cfg` (the user's hidden outline no longer fails it).
- [x] T2 Region-line drop tested where it happens (fallback `--+ Setup` over indented lines), not Markdown; comment and docs corrected.
- [x] T3 A view swap or a slide stops the toggle's fade and snaps the panel to its end state.
- [x] T4 The outline skips rebuilds while hidden and catches up when shown.
- [x] T5 Log: the toggle saves even when unchanged (harmless).

## 2026-11-08 — Outline toggle: the page list grows instead of snapping

- [x] T1 Hide: the outline's contents fade, then its empty panel shrinks away while the main panel grows; show is the reverse (grows back to the saved divider, then contents fade in). Saved offset untouched. Check.

## 2026-11-08 — sidebar_collapse_check on defaults

- [x] T1 `sidebar_collapse_check` backs up session.json / layout.cfg / general.cfg, starts from default layout and general settings, puts them back.
- [x] T2 The outline's empty message wraps: it held the sidebar at least 223 px wide (the check's real failure).

## 2026-11-09 — Sidebar: even gaps, square inner corners

- [x] T1 Outline split gap 6 px, same as the panels-to-toolbar gap. Checks.
- [x] T2 Corners round only on the sidebar's outer edges: top of the first box shown, bottom of the last (follows "Toolbar on top", outline hidden); the collapsed toolbar is round all round. Check.
- [x] T3 "Outer corners" setting resizes only corners that start round. Check.
- [x] T4 Docs (`features.md`, `open_items.md`).

## 2026-11-09 — Outline toggle: first show after starting hidden

- [x] T1 The split is laid out before the closed divider is measured: the first show after the app started with the outline hidden no longer errors (`dragger_positions`) or sits still then jumps. Check `outline_show_check`.

## 2026-11-09 — Sidebar corners animate instead of snapping

- [x] T1 Collapse / expand: the toolbar's inner-edge corners round / square with the slide's progress (its own style copy while sliding). Check.
- [x] T2 Toolbar on top: the main panel's bottom corners round / square with the outline's shrink. Check.
- [x] T3 Docs, `code_rules.md` exception (a style animating may be overridden in code while it animates).

## 2026-11-09 — Files with no extension: glyph label, `.` in Syntax

- [x] T1 A file with no extension shows the file glyph (dimmed) in the tree column and file header instead of "TXT". Check.
- [x] T2 A lone `.` in a language's extensions = files with no extension (Untitled too); the field keeps it; placeholder says so. Check.
- [x] T3 Docs (`features.md`, `open_items.md`).

## 2026-11-09 — Open files and folders from the command line

- [x] T1 Command-line paths (after `--` in dev, plain in the exported app; relative ones against `PWD`) open after the session restore, through the Open path; the last one is active. Check.
- [x] T2 A path that doesn't exist opens as an empty document there; the first save creates it, and any missing folders with a visible message; no errors on the way. (Dropped "kept across a restart": the session never keeps text, and quitting with typed text already asks to save.) Check.
- [x] T3 A folder path opens as a folder project (or switches to the one with that root). Check.
- [x] T4 Docs.

## 2026-11-09 — One window: a second launch hands over

- [x] T1 `SingleInstance` (handed its folder): pid lock (claim / release / other running), inbox (send / take, oldest first), a handover nobody takes clears the stale lock. Check.
- [x] T2 Editor, real window only: a second launch hands its paths (or "come forward") over and quits, else claims; the running one polls the inbox every 0.5 s, opens, asks for focus; releases on quit. Check.
- [x] T3 Docs.

## 2026-11-09 — The app is called Hako

- [x] T1 `config/name="Hako"` (window title, user folder); `app_userdata/TEXTBLOCKS` copied to `app_userdata/Hako` first, the old one kept as a backup. Check: the session restores from the new folder.
- [x] T2 Docs.

## 2026-11-09 — Hako's icon

- [x] T1 `standalone/hako.svg` (two stacked blocks on the dark tile, syntax colours); `application/config/icon` points at it. Check.
- [x] T2 Docs.

## 2026-11-09 — Packaging: the daily Hako on NixOS

- [x] T1 Export preset (only `hako.pck`, custom feature `hako_daily`, no checks / MCP plugin); daily runs use `~/.local/share/hako`. Check.
- [x] T2 `flake.nix`: builds `hako.pck` with the system's Godot, installs the `hako` launcher, `.desktop` entry (registered for text, not default) and icon. Check: build and run once.
- [x] T3 The launcher's one-window check before Godot starts (no flashing window); relative paths made absolute. Check: real two-launch test.
- [x] T4 Copy the current data (`app_userdata/Hako`) to `~/.local/share/hako` once.
- [x] T5 Tag `v0.1`; dotfiles: Hako input pinned to the tag + one line in `packages.nix` (edits shown first; the human partner commits and rebuilds).
- [x] T6 Docs, with "how to update your daily Hako".

## 2026-11-11 — Sidebar fades into the background toward the code

- [x] T1 Each sidebar box (nav, outline, toolbar, floating toolbar too) draws a strip on its inner edge, transparent → app background (bands; tuned to 200px, t²); drawn on the box's `draw` signal, no per-frame work. `Sidebar.set_side(right)` from `editor._set_sidebar_side`. Exception noted in `code_rules.md`. Check.
- [x] T2 Square inner corners: only if a corner still shows through the fade (per-side variations in `theme.tres`), else dropped.
- [x] T3 Docs (done with the scrollbar section below).

## 2026-11-11 — No scrollbars; edge fades are the cue

- [x] T1 Scrollbars hidden in the theme (empty styles, no width; wheel / keys still scroll). The CodeEdit's own bars keep their look through variations: vertical still follows the "draw scrollbar" setting, horizontal always shown. Check.
- [x] T2 `SideFade` (the sidebar's edge fade: curve, drawing, colour at a spot), handed to the sidebar's `EdgeFade`s so their top / bottom strips follow the side fade instead of solid panel colour. Check.
- [x] T3 Docs (both sections).

## 2026-11-11 — Performance pass: idle CPU

Measured (dev build, one core): 20.5% today; an empty Godot project idles at 2.6% with the same settings, so under 1% is out of reach without a slimmer Godot build (packaging, out of scope). Our timers, caret blink and `EdgeFade` polling measured as noise: no change there.

- [x] T1 `project.godot`: `low_processor_mode` on (redraw only on change), audio driver `Dummy` (no sound, its thread mixed silence). Only these lines staged. Check: measure.
- [x] T2 Loop speed follows window focus: 60 turns/s focused (no typing lag), 10/s in the background (`editor.gd`). Check: measure both.
- [x] T3 Measure the daily build; docs.
