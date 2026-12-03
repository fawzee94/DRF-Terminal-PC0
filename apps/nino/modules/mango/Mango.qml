import QtQuick
import Quickshell
import Quickshell.Io
import "Mango.js" as Mango

// The mango service: one `mmsg watch all-monitors` stream shared by every
// mango view, and the clicks that change mango. Made by Nino while a mango
// view is shown, destroyed (stream stopped) after the last one goes.
Item {
    id: root

    // Monitors, focus, tags and layouts ({ monitors: [...] }, Mango.js
    // parse); null until the first line, or once the stream has died...
    property var state: null
    // Mango's layouts, [{ symbol, name }] ([] until read)...
    property var layouts: []

    // Switch `monitor` to tag `index` (focus moves there first)...
    function switchTag(monitor, index) {
        dispatchOn(monitor, `view,${index},0`);
    }

    // Show or hide the special tag (tag 0) on `monitor` (focus moves there first)...
    function toggleSpecialTag(monitor) {
        dispatchOn(monitor, "toggle_special_tag");
    }

    // Set `monitor`'s active tag to layout `name` (focus moves there first)...
    function setLayout(monitor, name) {
        dispatchOn(monitor, `setlayout,${name}`);
    }

    // The stream: one full snapshot per line on every change. Window-title
    // changes come too; sameState drops them, so views only redraw on a
    // real change...
    Process {
        id: watch
        command: ["mmsg", "watch", "all-monitors"]
        running: true
        // A spawn that fails never starts (lore.md L34): this tells the two apart...
        property bool spawned: false
        property bool badLineWarned: false
        onStarted: spawned = true
        stdout: SplitParser {
            onRead: line => root.take(line)
        }
        onRunningChanged: if (!running) root.streamEnded()
    }

    // Mango's layouts, read once...
    Process {
        command: ["mmsg", "get", "layouts"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.layouts = root.layoutsOf(text)
        }
    }

    // ---- Helpers ----

    // One stream line in: a new state only if something shown changed...
    function take(line) {
        const next = Mango.parse(line);
        if (next === null) {
            if (!watch.badLineWarned) console.warn(`[mango] skipped a line that isn't mango's state: ${line.slice(0, 80)}`);
            watch.badLineWarned = true;
            return;
        }
        if (!Mango.sameState(state, next)) state = next;
    }

    // The stream stopped (mmsg missing, mango gone): views go empty...
    function streamEnded() {
        console.warn(watch.spawned ? "[mango] the mmsg stream ended — views stay empty until they leave and come back, or Nino reloads"
            : "[mango] \"mmsg\" failed to start — is it on PATH?");
        state = null;
    }

    // `mmsg get layouts` text → [{ symbol, name }] ([] if unreadable)...
    function layoutsOf(text) {
        try { return JSON.parse(text).layouts || []; } catch (e) { return []; }
    }

    // Run a dispatch on `monitor`: focus it first unless it's already focused.
    // One shell, so focusmon surely lands before the action; the names go in
    // as arguments ($1, $2), never pasted into the script...
    function dispatchOn(monitor, action) {
        const focused = state ? state.monitors.find(m => m.focused) : null;
        if (focused && focused.name === monitor) {
            Quickshell.execDetached(["mmsg", "dispatch", action]);
            return;
        }
        Quickshell.execDetached(["sh", "-c", 'mmsg dispatch "focusmon,$1" >/dev/null && mmsg dispatch "$2"', "sh", monitor, action]);
    }
}
