import QtQuick

// Shared contract for every polling data source (cursor now; audio,
// clipboard, processes later). A deliberate exception to the has-a
// composition default in docs/code_rules.md: every concrete service needs
// near-identical ref-counted subscribe/poll/fail-quietly plumbing, and
// forwarding that by hand in each one would be pure noise.
//
// A concrete service's root element *is* a ServiceBase (QML type
// inheritance — `ServiceBase { ... }` as the file's own root), overriding
// poll() and owning whatever Process actually fetches a reading. This
// base never spawns anything itself, so it can't enforce the
// spawn-failure latch pattern (lore.md L34) structurally — follow it by
// hand inside poll(): latch `started` in the Process's onStarted, and
// treat onRunningChanged(false) with started still false as "failed to
// spawn."
//
// One-shot consumption (a queryOnce-style "give me one fresh reading
// without subscribing") is deliberately left out until something real
// needs it — see docs/open_items.md.
//
// Item rather than QtObject: QtObject has no default property (lore.md
// L7), so it couldn't hold the Timer below as a plain child.
Item {
    id: root

    // For this service's own warnings, so a failure says which service...
    property string serviceName: "Service"

    // Set by the concrete service, usually straight from config...
    property int pollIntervalMs: 1000

    // The latest successfully parsed reading. Shape is entirely up to the
    // concrete service — this file never looks inside it...
    property var lastReading: null

    // How many callers currently want data from this service...
    property int refCount: 0

    // Only the first failure in a run of them warns — a flaky poll that
    // fails every single tick would otherwise spam the log forever...
    property bool pollFailing: false

    Timer {
        id: pollTimer
        // Floored at 1: a missing/mistyped config value reads as 0, and a
        // repeating 0ms timer would spin the event loop spawning
        // processes as fast as it can...
        interval: Math.max(1, root.pollIntervalMs)
        repeat: true
        onTriggered: root.runPoll()
    }

    // One more caller wants data. The very first subscriber gets an
    // immediate reading rather than waiting a full interval for one...
    function request() {
        refCount++;
        if (refCount === 1) {
            runPoll();
            pollTimer.start();
        }
    }

    // Calls the concrete service's poll(), catching whatever it throws so
    // one bad reading can't take the polling loop down with it...
    function runPoll() {
        try {
            poll();
            // A later success after a failing streak is worth going quiet
            // about again, silently...
            pollFailing = false;
        } catch (e) {
            if (!pollFailing) {
                console.warn(`[${root.serviceName}] poll failed: ${e.message}`);
                pollFailing = true;
            }
        }
    }

    // One fewer caller wants data — stops the timer once nobody's left...
    function release() {
        if (refCount === 0) return;
        refCount--;
        if (refCount === 0) pollTimer.stop();
    }

    // Subclass contract — the base has nothing of its own to poll...
    function poll() {
        throw new Error("poll() not implemented — subclass must override it");
    }
}
