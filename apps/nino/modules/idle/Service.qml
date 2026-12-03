import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Idle and lock: two idle timers (lock, suspend), the awake toggle, the
// `idle` IPC, and starting Nino's lock program (lock.qml). Only the Nino
// holding the idle lock file is in charge; another one waits for it.
Item {
    id: root

    // The module's options from config...
    property var options: ({})
    // Borrowed: the wallpaper service and Nino's screen (module.json uses)...
    property var services: ({})

    // This Nino holds the idle lock file: its timers and calls work...
    property bool inCharge: false
    // Awake: idle does nothing (a manual lock still works). Not saved:
    // a restart always starts with it off...
    property bool awake: false

    readonly property int lockAfter: number("lockAfter", 300)
    readonly property int suspendAfter: number("suspendAfter", 420)
    readonly property int screensOffAfter: number("screensOffAfter", 30)
    readonly property int lockGrace: number("lockGrace", 2)
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    function toggleAwake() {
        if (inCharge) awake = !awake;
    }

    // Start the lock program, detached so it outlives Nino. `fade` false
    // shows it at once (before sleep); `grace` = seconds a key or a move
    // takes it back off (idle only). flock -n: a lock already up wins...
    function lock(fade, grace) {
        if (!inCharge) return;
        const env = [
            "NINO_LOCK_SCREEN=" + screenName(),
            "NINO_LOCK_WALLPAPERS=" + JSON.stringify(wallpapers()),
            "NINO_LOCK_FADE=" + (fade ? "1" : "0"),
            "NINO_LOCK_GRACE=" + grace,
            "NINO_LOCK_SCREENS_OFF=" + screensOffAfter
        ];
        Quickshell.execDetached(["env"].concat(env, ["flock", "-n", runtimeDir + "/nino-lock.lock",
            "qs", "-p", Quickshell.shellPath("lock.qml")]));
    }

    // Idle long enough to lock (not while awake, not when 0)...
    IdleMonitor {
        enabled: root.inCharge && !root.awake && root.lockAfter > 0
        timeout: root.lockAfter
        onIsIdleChanged: if (isIdle) root.lock(true, root.lockGrace)
    }

    // ...and long enough to suspend...
    IdleMonitor {
        enabled: root.inCharge && !root.awake && root.suspendAfter > 0
        timeout: root.suspendAfter
        onIsIdleChanged: if (isIdle) Quickshell.execDetached(["systemctl", "suspend"])
    }

    // In charge: holds the idle lock file while this Nino lives. flock
    // waits while another Nino holds it; "held" says we got it. The loop
    // ends when this Quickshell is gone (even after a crash), freeing
    // the file for the next Nino...
    Process {
        running: true
        // -o: the lock stays with flock itself, so stopping this Process
        // (a reload) frees it even though the shell loop lives on...
        command: ["flock", "-o", root.runtimeDir + "/nino-idle.lock", "sh", "-c",
            "echo held; while kill -0 " + Quickshell.processId + " 2>/dev/null; do sleep 2; done"]
        stdout: SplitParser {
            onRead: line => { if (line === "held") root.inCharge = true; }
        }
    }

    // Lock before every sleep: at once, no fade, no grace...
    SleepHook {
        id: sleepHook
        active: root.inCharge
        // Start a lock at once — or, one already up (flock -n: no second),
        // tell it to drop grace and show fully before the sleep goes...
        onSleeping: {
            root.lock(false, 0);
            Quickshell.execDetached(["qs", "-p", Quickshell.shellPath("lock.qml"), "ipc", "call", "lock", "prepareForSleep"]);
        }
    }

    // `qs ipc call idle lock` / `toggleAwake` (keybinds). lockUp: lock.qml
    // says it's up, so a waiting sleep may go...
    IpcHandler {
        target: "idle"
        function lock(): void { root.lock(true, 0); }
        function toggleAwake(): void { root.toggleAwake(); }
        function lockUp(): void { sleepHook.lockUp(); }
    }

    // The screen Nino is on ("" before it's known)...
    function screenName() {
        const screen = services.screen;
        return screen ? screen.name : "";
    }

    // Each screen's wallpaper file, from the wallpaper module if it runs...
    function wallpapers() {
        const wallpaper = services["wallpaper/wallpaper"];
        const files = {};
        if (!wallpaper) return files;
        for (const screen of Quickshell.screens) files[screen.name] = wallpaper.fileFor(screen.name);
        return files;
    }

    // An option as a whole number of seconds, or its default...
    function number(name, fallback) {
        return options && typeof options[name] === "number" ? Math.round(options[name]) : fallback;
    }
}
