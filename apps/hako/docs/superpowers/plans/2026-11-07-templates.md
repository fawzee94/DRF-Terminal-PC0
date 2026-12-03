# Templates — plan

Save menu: "Save as template…" names the current text and keeps it. New
button right-click: a new document from any template, delete one, or
open the templates folder.

## Decisions (brainstorm, 2026-11-07)

- A template is a plain file in `user://templates/` (its name is the file
  name, extension included). Plain copies: no placeholders, no shortcut.
- Save as template: a name dialog (the shared `_ask_name`), pre-filled
  with the document's file name, stem selected; Untitled: empty. A name
  that exists asks "Replace it?". No "/" in names, not empty.
- New button right-click menu: "New document" (its keys), the templates
  (sorted), "Delete template ▸" submenu, "Open templates folder". None
  yet: a greyed "No templates yet", the submenu greyed. A plain click /
  Ctrl+N stays a blank document.
- Delete template: asked ("Delete template note.md?"), to the trash.
- A document from a template is Untitled carrying the extension
  (`Untitled-3.gd`): highlighted at once, unsaved (it has text), undo
  history empty, no boxes (as every Untitled). Save's dialog suggests
  `Untitled-3.gd`.

## Who does what

- `Templates` (new, `standalone/templates.gd`, static, folder handed in
  as a parameter so it's reusable): `names(dir)`, `text_of(dir, name)`,
  `save(dir, name, text)`, `name_problem(name)`.
- `DocumentManager.new_document(text = "", extension = "")`: id
  `Untitled-N` or `Untitled-N.ext`, the text in, undo cleared.
- `Sidebar`: Save menu item → `save_as_template_requested`; New button
  right-click menu → `new_from_template_requested(name)`,
  `template_delete_requested(name)`, `templates_folder_requested`. The
  menu lists `Templates.names()` each time it opens (project code may
  reach its own folder).
- `Editor`: the dialogs, then `Templates` / `DocumentManager`; trash and
  `OS.shell_open` for the folder.

## Tasks

### T1 Templates store + documents from text
- `Templates` with a self-check; `new_document(text, extension)`;
  Untitled Save dialog suggests the Untitled name with its extension.
- Check: names sorted, hidden files skipped; save / text_of round trip;
  name problems; `new_document("x", "gd")` → `Untitled-N.gd`, GDScript
  comments, text in, no undo, unsaved; Save dialog's suggested name.

### T2 Save as template
- Save menu item; editor name dialog, replace confirm.
- Check: the item asks; dialog pre-filled (stem selected), Untitled
  empty; saved file has the text; an existing name asks, Cancel keeps
  the old one, OK replaces.

### T3 New menu
- Right-click menu built from the folder each time it opens: templates,
  greyed "No templates yet", Delete submenu (asked, trash), Open folder.
- Check: items listed in order; picking one opens `Untitled-N.ext` with
  its text; empty folder → greyed rows; delete asks, OK removes, Cancel
  keeps; the folder request is sent.

### T4 Click-test, docs.
