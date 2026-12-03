import Quickshell.Io

// Polls the compositor for the pointer's global position. There's no way
// to watch for it (lore.md L27) — mango only answers one-shot queries via
// `mmsg get cursorpos` — so this is ServiceBase's ref-counted polling
// applied to that one command.
//
// ServiceBase is same-directory, so no import is needed for it (lore.md
// L2) — this file's root element simply *is* one.
ServiceBase {
    id: root

    // So ServiceBase's own warnings say "Cursor", not "Service"...
    serviceName: "Cursor"
    // ~60 polls a second by default; whoever creates this sets it (Nino
    // feeds config's cursorPollIntervalMs) — lib never reads config...
    pollIntervalMs: 16

    Process {
        id: cursorProc
        command: ["mmsg", "get", "cursorpos"]

        // Latched true the moment the process actually starts (lore.md
        // L34) — a failed spawn never fires onStarted at all, only
        // onRunningChanged(false), so this is what tells the two apart...
        property bool spawnConfirmed: false
        // Parsed in onStreamFinished, which fires before onExited
        // (lore.md L35) — held here until the exit code says whether to
        // trust it...
        property var pendingReading: null
        // Only the first failing exit in a row warns, the same "quiet
        // after the first" shape as ServiceBase's own pollFailing, kept
        // separate because this failure path is asynchronous and
        // ServiceBase's try/catch around poll() can't see it...
        property bool exitFailing: false

        onStarted: spawnConfirmed = true

        onRunningChanged: {
            // Dropped back to not-running without ever starting means the
            // spawn itself failed — e.g. "mmsg" isn't on PATH...
            if (!running && !spawnConfirmed) {
                console.warn(`[${root.serviceName}] "mmsg" failed to spawn — is it on PATH?`);
            }
            // Reset either way, ready for the next poll's attempt...
            spawnConfirmed = false;
        }

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    cursorProc.pendingReading = JSON.parse(text);
                } catch (e) {
                    // Leave it null — onExited below decides what that means...
                    cursorProc.pendingReading = null;
                }
            }
        }

        onExited: exitCode => {
            if (exitCode === 0 && cursorProc.pendingReading) {
                root.lastReading = cursorProc.pendingReading;
                exitFailing = false;
            } else if (!exitFailing) {
                console.warn(`[${root.serviceName}] "mmsg get cursorpos" exited ${exitCode}`);
                exitFailing = true;
            }
            cursorProc.pendingReading = null;
        }
    }

    // Overrides ServiceBase's stub. Skips a tick rather than overlapping
    // spawns if the previous call somehow hasn't exited yet...
    function poll() {
        if (cursorProc.running) return;
        cursorProc.running = true;
    }
}
