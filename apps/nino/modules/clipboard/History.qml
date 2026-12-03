import QtQuick
import Quickshell
import Quickshell.Io
import "Clipboard.js" as Clipboard

// The clipboard history, read from cliphist once when made (Nino makes
// this service when the card opens, and drops it when the card closes,
// so every opening reads a fresh list). cliphist records on its own
// (`wl-paste --watch cliphist store`); this only reads and copies.
Item {
    id: root

    // Newest first; see Clipboard.js for an entry's fields...
    property var entries: []
    // cliphist or wl-copy isn't installed: the card says so...
    property bool missing: false
    // The list has been read (an empty list then means no history)...
    property bool loaded: false
    // Copied paths that are folders (filled in just after the list)...
    property var folders: []

    // Exit code the reader uses for "a tool is missing"...
    readonly property int missingCode: 127

    // Checks both tools first, then lists with long previews so the
    // filter sees more than cliphist's default 100 characters...
    Process {
        running: true
        command: ["sh", "-c", "command -v cliphist >/dev/null && command -v wl-copy >/dev/null || exit 127; cliphist -preview-width 500 list"]
        stdout: StdioCollector { id: listing }
        onExited: code => {
            root.missing = code === root.missingCode;
            root.entries = root.missing ? [] : Clipboard.parseList(listing.text);
            root.loaded = true;
            folderCheck.check(Clipboard.checkPaths(root.entries));
        }
    }

    // One shell for all paths: prints back the ones that are folders. The
    // paths go in as arguments ("$@"), never into the script itself...
    Process {
        id: folderCheck
        stdout: StdioCollector { onStreamFinished: root.folders = text.split("\n").filter(p => p !== "") }
        function check(paths) {
            if (paths.length === 0) return;
            command = ["sh", "-c", 'for p; do [ -d "$p" ] && printf "%s\\n" "$p"; done; true', "sh"].concat(paths);
            running = true;
        }
    }

    // Put an entry back on the clipboard. Detached: wl-copy keeps serving
    // the paste after the card (and this service) are gone (lore.md L42)...
    function copy(entry) {
        Quickshell.execDetached(["sh", "-c", Clipboard.copyCommand(entry)]);
    }
}
