import QtQuick
import Quickshell
import Quickshell.Io
import "Notes.js" as Notes

// The notes: every .txt in one folder, read in one go, shared by the
// icon, the list card and every open note card. Note cards write their
// own files and report here (saved / removed), so the list stays current
// without reading the folder again; the list card asks for a fresh read
// when it opens (reload), to catch files changed by other apps.
Item {
    id: root

    // The module's options from config (Nino hands them in): `folder`...
    property var options: ({})
    // The folder, "~" expanded; the default if no option came in (a card
    // opened over IPC with no notes view on screen)...
    readonly property string folder: Notes.expandHome(options && typeof options.folder === "string" && options.folder !== ""
        ? options.folder : defaultFolder, Quickshell.env("HOME"))
    // Last edited first; see Notes.js for a note's fields...
    property var notes: []
    // The folder has been read at least once...
    property bool loaded: false
    // File names handed out for new notes not saved yet — two "+" in the
    // same minute mustn't get the same file...
    property var pending: []

    readonly property string defaultFolder: "~/Documents/NinoNotes"

    // Read once made, and again if a config reload moves the folder...
    Component.onCompleted: reload()
    onFolderChanged: reload()

    // Makes the folder if it's missing, then prints each note as
    // "<mtime>\0<path>\0<text>\0"; the folder comes in as "$1"...
    Process {
        id: reader
        command: ["sh", "-c", 'mkdir -p "$1" && for f in "$1"/*.txt; do [ -f "$f" ] || continue; '
            + 'printf "%s\\0%s\\0" "$(stat -c %Y "$f")" "$f"; cat "$f"; printf "\\0"; done', "sh", root.folder]
        stdout: StdioCollector {
            onStreamFinished: {
                root.notes = Notes.parseDump(text);
                root.loaded = true;
            }
        }
    }

    // Read the folder again (a read already running is left to finish)...
    function reload() {
        if (!reader.running) reader.running = true;
    }

    // A path for a new note, not used by any note or other new one...
    function newPath() {
        const taken = notes.map(n => Notes.fileName(n.path)).concat(pending);
        const name = Notes.newName(new Date(), taken);
        pending = pending.concat([name]);
        return folder + "/" + name;
    }

    // A note card wrote its file: the list gets its new text, first...
    function saved(path, text) {
        notes = Notes.withSaved(notes, path, text, Date.now() / 1000);
    }

    // Delete a note's file (an emptied note, on close) and drop it...
    function remove(path) {
        Quickshell.execDetached(["rm", "-f", "--", path]);
        notes = Notes.withoutNote(notes, path);
    }

    // Put a note's whole text on the clipboard, read from its file...
    function copy(path) {
        Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", path]);
    }
}
