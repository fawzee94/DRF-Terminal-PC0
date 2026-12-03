import QtQuick
import Quickshell
import Quickshell.Io
import "Mango.js" as Mango

// The windows service: one `mmsg watch all-clients` stream shared by every
// view that shows windows (the windows view, the tags view's tag 0), and
// the clicks that act on a window. Made by Nino while such a view is
// shown, destroyed (stream stopped) after the last one goes.
Item {
    id: root

    // Every open window ([{ id, app, title, monitor, tags, focused, urgent,
    // visible, scratchpad }], Mango.js parseWindows); null until the first
    // line, or once the stream has died...
    property var windows: null

    // Focus a window; mango brings it into view (its tag, its monitor —
    // lore.md L83). A hidden scratchpad or tag-0 window comes up on Nino's
    // screen (Mango.js focusSteps). One shell, so the steps run in order;
    // they go in as arguments ($1, $2...), never pasted into the script.
    // Not `focus`: every Item has a `focus` property that hides a function
    // of that name...
    function focusWindow(window, ninoScreen) {
        const steps = Mango.focusSteps(window, ninoScreen);
        // "$1" left unquoted on purpose: "focusid client,7" must reach mmsg
        // as two words (mmsg dispatch focusid client,7)...
        const script = steps.map((step, i) => "mmsg dispatch $" + (i + 1)).join(" >/dev/null && ");
        Quickshell.execDetached(["sh", "-c", script, "sh"].concat(steps));
    }

    // Close a window (as SUPER+Q on it)...
    function closeWindow(id) {
        Quickshell.execDetached(["mmsg", "dispatch", "killclient", `client,${id}`]);
    }

    // The stream: every window, one line per change — titles included,
    // which the list shows...
    Process {
        id: watch
        command: ["mmsg", "watch", "all-clients"]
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

    // ---- Helpers ----

    // One stream line in: new windows only if something changed...
    function take(line) {
        const next = Mango.parseWindows(line);
        if (next === null) {
            if (!watch.badLineWarned) console.warn(`[mango] skipped a line that isn't mango's windows: ${line.slice(0, 80)}`);
            watch.badLineWarned = true;
            return;
        }
        if (!Mango.sameState(windows, next)) windows = next;
    }

    // The stream stopped (mmsg missing, mango gone): views go empty...
    function streamEnded() {
        console.warn(watch.spawned ? "[mango] the mmsg windows stream ended — views stay empty until they leave and come back, or Nino reloads"
            : "[mango] \"mmsg\" failed to start — is it on PATH?");
        windows = null;
    }
}
