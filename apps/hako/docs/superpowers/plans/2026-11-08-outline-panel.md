# Outline: own panel, filter, fold-proof fallback — plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** the outline moves into its own rounded panel under the
sidebar's main panel, gets a filter bar, and its fallback (files with no
patterns) stops losing rows inside folds.

**Builds on:** `docs/superpowers/specs/2026-11-08-outline-design.md`,
`docs/superpowers/plans/2026-11-08-outline.md` (done).

## Decisions (brainstorm, 2026-11-08)

- **Fallback:** a pure indent reader in `Outline` replaces the box
  regions. A non-empty, non-comment line followed by more-indented
  lines is a container; nested by indent. Comment lines skipped (first
  non-space chars `#`, `//`, `/*`, `*`, `--`, `;`). A header with no
  letters / digits (`{`) takes the nearest non-empty line above (row
  name and jump line). Folds and box settings don't change it. The
  parser stays the refresh trigger. `from_regions` is deleted.
- **Panel:** the sidebar becomes `OutlineSplit` (`SplitMemory`,
  `section = "outline"`) holding `NavPanel` (as today, the files part
  back to how it was before the outline) and a new `OutlinePanel`
  (`PanelContainer`, same look as `NavPanel`) with the `OutlinePane`
  inside. 6px between the panels, like the sidebar's other gap. The
  divider drags, offset remembered.
- **Other views (Open, Settings, Find):** the outline panel hides and
  the view gets the full height; back to Documents it shows again.
  My call: it fades out / in **with the view swap** (it joins
  `_with_header`'s list for the Documents view) and is hidden at the
  swap point. A height slide inside a split can't run smoothly (the
  split keeps its offset until the panel is hidden), so the slide I
  mentioned in the brainstorm is replaced by this fade.
- **Collapsed sidebar:** the outline panel hides with `NavPanel`.
- **Filter:** a `LineEdit` at the bottom of the panel (" Filter", clear
  button, like `DocumentFilter`). Keeps rows whose name contains the
  text (any case) with their whole subtree, plus the parents of
  matches. Enter jumps to the first match (display order); Esc clears.
  The text stays when the document changes (not saved to disk).
  Nothing left → "Nothing to outline".

## Review focus

1. Brace-on-its-own-line code (`foo()\n{\n\tx\n}`) gives one row named
   `foo()`, not two. → T1 `generic_brace_line`.
2. A folded block in a fallback file keeps its child rows. → T1
   `generic_ignores_folds` (pure: no CodeEdit involved) + T2
   `fallback_folded`.
3. Toolbar on top / bottom still lands outside the split
   (`set_toolbar_top` moves `ToolsPanel` to index 0 / -1). → T3.
4. Filtering 2000 rows mid-typing: incremental path (same order), no
   full rebuild. → T2 `filter_keeps_rows`.
5. Esc in the outline filter doesn't also close / go back in the
   sidebar. → T2 `escape_clears_only`.

---

### Task 1: `Outline` fallback + filter (pure)

**Files:** modify `standalone/outline.gd`, `standalone/outline_check.gd`.

**Interfaces (produces):**
- `Outline.build(lines, extension)`: an extension with no language now
  returns `_generic(lines)` instead of `[]`.
- `static func filtered(items : Array[Item], text : String) -> Array[Item]`:
  new items; `""` → the items unchanged (same array is fine). An item
  whose name contains `text` (`findn`) is kept with all its children;
  otherwise kept only if some child is, holding the filtered children.
- `from_regions` deleted; its lone-bracket helper `_named_line` stays.

- [ ] **Step 1: checks** (replace `_fallback_regions`):
  - `generic_tree`: `build("a:\n\tb\n\t\tc\n\td\ne", "txt")` → `a:(b)`,
    names trimmed, containers only (`b` holds `c`; `d`, `e` aren't
    containers): `_tree == "a::C(b:C)"`.
  - `generic_brace_line`: `"foo()\n{\n\tx\n}"` → one row `foo():C`,
    line 0. `"pkgs:\n\n{\n\tx\n}"` → `pkgs::C`.
  - `generic_comments`: `"// a\n\t// b\nreal\n\tx"` → `real:C` only.
  - `generic_ignores_folds`: same lines → same items (pure, no editor):
    documented by the check's comment; the T2 check covers folds.
  - `plain_text_empty`: `"plain words"` → `[]`.
  - `filtered_keeps_parents`: gd `class Inner:\n\tvar speed\n\tfunc b():\n\t\tpass\nfunc spin():\n\tpass`,
    `filtered(…, "SP")` → `Inner:C(speed:P) spin:M`; `filtered(…, "inner")`
    → `Inner:C(speed:P b:M)`; `filtered(…, "zz")` → `[]`; input unchanged.
- [ ] **Step 2: run** → fails.
- [ ] **Step 3: implement**; drop `from_regions` (and its use in
  `outline_pane.gd`: the unknown-extension branch now goes through
  `build`).
- [ ] **Step 4: run** `outline_check`, `outline_pane_check` → ok.
- [ ] **Step 5: tick T1, commit.**

### Task 2: Filter bar in `OutlinePane`

**Files:** modify `standalone/outline_pane.gd`, `standalone/outline_pane.tscn`
(not open in the editor: text edit OK; check first), `standalone/outline_pane_check.gd`.

**Interfaces (produces):** `@onready var filter : LineEdit = %Filter`
(bottom of the pane, " Filter", `clear_button_enabled`); the filter
text survives `set_document`.

Rebuild uses `Outline.filtered(items, filter.text)` after sorting.
Typing in the filter → `_rebuild(true)` (incremental path when order
holds). Enter (`text_submitted`) → jump to the first row in display
order whose name contains the text. Esc (`ui_cancel` in `gui_input`) →
`accept_event()`, clear, rebuild.

- [ ] **Step 1: checks** in `outline_pane_check.gd`:
  - `filter_rows`: text `"sp"` → rows `speed` only (+ parents);
    `"inner"` → `Inner`, `x`, `b`.
  - `filter_keeps_rows`: from `"sp"` to `"spe"` → the `speed` row is
    the same object.
  - `filter_enter_jumps`: `"b"` + `text_submitted` → caret on `b`'s line.
  - `escape_clears_only`: Esc event on the filter → text empty, all
    rows back, event accepted.
  - `filter_survives_switch`: `set_document` to another text → filter
    text kept and applied.
  - `fallback_folded`: a `.txt` with `"a:\n\tb:\n\t\tc"`, fold line 0,
    refresh → rows still `a:`, `b:`.
- [ ] **Step 2: run** → fails.
- [ ] **Step 3: implement.**
- [ ] **Step 4: run** `outline_check`, `outline_pane_check` → ok.
- [ ] **Step 5: tick T2, commit.**

### Task 3: Own panel in the sidebar

**Files:** `standalone/sidebar.tscn` (**Godot editor via MCP**),
`standalone/sidebar.gd`, `standalone/outline_sidebar_check.gd`.

Scene: `OutlineSplit` moves from `DocumentsView` to the `Sidebar` root,
at `NavPanel`'s place; `NavPanel` goes into it as the first child; the
files nodes go back to `DocumentsView` (after `ProjectBar`, in their old
order) and `FilesBox` is deleted; a new `OutlinePanel`
(`PanelContainer`, unique name) is the split's second child, holding
`OutlinePane`. Both panels expand; stretch ratio 1.5 on `NavPanel`.
Sidebar: `set_collapsed` hides `outline_panel` too; `_with_header` for
the Documents view also returns `outline_panel`; when another view is
shown `outline_panel` ends hidden (and shown again with Documents).

- [ ] **Step 1: update `outline_sidebar_check.gd`**: the split is a
  child of the sidebar holding `NavPanel` and `OutlinePanel`; the files
  nodes are back under `DocumentsView`; Settings shown → outline panel
  hidden after the swap, back → shown; collapse → hidden, expand →
  shown; toolbar top / bottom → `ToolsPanel` index 0 / last, outside
  the split; the rest as before (follows switch, typing, offset saved,
  empty on close).
- [ ] **Step 2: run** → fails.
- [ ] **Step 3: scene through the editor; sidebar code.**
- [ ] **Step 4: run** it plus `folder_sidebar_check`, `file_header_swap_check`,
  `sidebar_collapse_check`, `sidebar_side_check`, `toolbar_top_check`,
  `document_swap_check`, `view_swap_check` → all ok (user files backed up).
- [ ] **Step 5: tick T3, commit** (not `theme.tres` if Godot reorders it: restore).

### Task 4: Click-test, docs

- [ ] Partner tries it; fixes go in this line.
- [ ] `features.md` Outline section (panel, filter, fallback);
  `open_items.md`: the fold question resolved (decision below).
- [ ] Tick T4, commit.
