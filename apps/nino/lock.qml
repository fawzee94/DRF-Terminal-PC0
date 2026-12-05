import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Io
import "config"
import "lib"
import "nino"
import "nino/Lock.js" as Lock

// Nino's lock screen: its own small program (`qs -p lock.qml`), started
// by the idle module, so a Nino crash or reload never touches a lock.
// Every screen shows its wallpaper, Nino's screen the tarot card with
// the clock and password field. The fades are a normal overlay window per
// screen; the session lock itself is opaque and only starts once the
// overlay is fully shown, and is released over it before it fades out —
// so mango's black stays under the lock (allow_lock_transparent=0) and a
// monitor re-added after a suspend never shows the desktop. Exits once
// unlocked.
// Set up through NINO_LOCK_* variables (nino/Lock.js).
ShellRoot {
    id: root

    // Never reload while locked: a reload starts every property over
    // (grace back on, the lock see-through again) — a file written in this
    // folder (sync-nino, git pull) must not touch a running lock...
    settings.watchFiles: false

    // What Nino handed over in the environment...
    readonly property var setup: Lock.parseEnv({
        NINO_LOCK_SCREEN: Quickshell.env("NINO_LOCK_SCREEN"),
        NINO_LOCK_WALLPAPERS: Quickshell.env("NINO_LOCK_WALLPAPERS"),
        NINO_LOCK_FADE: Quickshell.env("NINO_LOCK_FADE"),
        NINO_LOCK_GRACE: Quickshell.env("NINO_LOCK_GRACE"),
        NINO_LOCK_SCREENS_OFF: Quickshell.env("NINO_LOCK_SCREENS_OFF"),
        NINO_LOCK_TEST_UNLOCK_AFTER: Quickshell.env("NINO_LOCK_TEST_UNLOCK_AFTER")
    })
    // The screen with the card (Nino's, else the first)...
    readonly property string cardScreen: Lock.cardScreen(Quickshell.screens.map(s => s.name), setup.screen)
    readonly property int fadeMs: setup.fade ? ConfigLoader.data.animations.lock.durationMs : 0
    // How much of the overlay shows (0 = see-through, 1 = all), on every
    // screen. Fading in starts see-through; the sleep path shows all at once...
    property real shown: setup.fade ? 0 : 1
    // The session lock is wanted: at once on the sleep path, else once the
    // fade-in is done; false again on unlock (released over the overlay)...
    property bool locking: !setup.fade
    // True from the first unlock request: input stops counting...
    property bool leaving: false
    // In the grace time any key or pointer move unlocks, no password...
    property bool inGrace: setup.graceMs > 0
    // A sleep is waiting for this lock to be fully up (from the start on
    // the sleep path, or told over IPC by Nino's sleep hook)...
    property bool sleepComing: !setup.fade
    // Bumped on every wrong password (the card flashes), and the last
    // check's problem ("" = none)...
    property int wrongCount: 0
    property string errorText: ""
    // What's typed so far (kept here: keys come from any screen), and
    // Caps Lock...
    property string password: ""
    property bool capsOn: false
    // The screens the lock has put to sleep (woken again on input)...
    property var sleptScreens: []

    // The lock itself: one surface per screen, made by Quickshell...
    WlSessionLock {
        id: sessionLock
        locked: root.locking
        // Mango confirms the lock: tell the Nino that started it (this
        // folder), so a waiting sleep can go...
        onSecureStateChanged: if (secure && root.sleepComing) root.reportUp()

        WlSessionLockSurface {
            id: surface
            // Opaque: it only starts once the overlay under it is fully shown...
            color: "black"

            LockScreen {
                anchors.fill: parent
                wallpaper: root.setup.wallpapers[surface.screen ? surface.screen.name : ""] || ""
                withCard: surface.screen !== null && surface.screen.name === root.cardScreen
                inGrace: root.inGrace
                busy: pam.active || root.leaving
                wrongCount: root.wrongCount
                errorText: root.errorText
                typed: root.password.length
                capsOn: root.capsOn
                onGraceBroken: root.unlock()
                onActivity: root.activity()
                onKeyPressed: event => root.key(event)
            }
        }
    }

    // The overlay: one window per screen, the same look, carrying the fades.
    // Over the desktop before the lock starts (it takes the keys then, for
    // grace and early typing) and after it's released (click-through)...
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: overlay
            required property var modelData
            screen: modelData
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nino-lock"
            WlrLayershell.keyboardFocus: root.leaving ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            // Leaving: clicks go through to the desktop (an empty region)...
            mask: Region { item: root.leaving ? null : overlayScreen }

            LockScreen {
                id: overlayScreen
                anchors.fill: parent
                opacity: root.shown
                wallpaper: root.setup.wallpapers[overlay.modelData.name] || ""
                withCard: overlay.modelData.name === root.cardScreen
                inGrace: root.inGrace
                busy: pam.active || root.leaving
                wrongCount: root.wrongCount
                errorText: root.errorText
                typed: root.password.length
                capsOn: root.capsOn
                onGraceBroken: root.unlock()
                onActivity: root.activity()
                onKeyPressed: event => root.key(event)
            }
        }
    }

    // Password checks against the "nino-lock" PAM service...
    PamContext {
        id: pam
        config: "nino-lock"
        property string password: ""
        // PAM asks for the password: hand it over once...
        onPamMessage: if (responseRequired) respond(password)
        onCompleted: result => {
            password = "";
            if (result === PamResult.Success) root.unlock();
            else root.wrongCount++;
        }
        onError: error => {
            password = "";
            root.errorText = "can't check: " + PamError.toString(error);
        }
    }

    // Fade in at start (or show at once), then lock...
    NumberAnimation {
        id: fadeIn
        target: root
        property: "shown"
        to: 1
        duration: root.fadeMs
        running: true
        onFinished: if (!root.leaving) root.locking = true
    }

    // Unlocked (the lock already released): fade the overlay out, then end...
    NumberAnimation {
        id: fadeOut
        target: root
        property: "shown"
        to: 0
        duration: root.fadeMs
        onFinished: shellExit.exit()
    }

    Timer {
        interval: Math.max(1, root.setup.graceMs)
        running: root.inGrace
        onTriggered: root.inGrace = false
    }

    // Development escape: unlocks on its own (unset in real use)...
    Timer {
        interval: Math.max(1, root.setup.testUnlockAfterMs)
        running: root.setup.testUnlockAfterMs > 0
        onTriggered: {
            console.warn("[lock] test escape: unlocking");
            root.unlock();
        }
    }

    // Screens off after screensOffMs with no input...
    Timer {
        id: screensOff
        interval: Math.max(1, root.setup.screensOffMs)
        running: root.setup.screensOffMs > 0 && !root.leaving
        onTriggered: root.sleepScreens()
    }

    ShellExit { id: shellExit }

    // Never locked within 5 s of asking (the compositor refused, another
    // locker holds the session): end, so the lock file is free for the
    // next try...
    Timer {
        interval: 5000
        running: root.locking
        onTriggered: if (!sessionLock.secure) {
            console.warn("[lock] the session never locked — exiting");
            shellExit.exit();
        }
    }

    // Monitors re-added (around a suspend) come back awake: the names the
    // lock slept no longer mean asleep — toggling them would darken them...
    Connections {
        target: Quickshell
        function onScreensChanged() { root.sleptScreens = []; }
    }

    // `qs -p lock.qml ipc call lock prepareForSleep` (Nino's sleep hook,
    // when this lock was already up): no grace, fully shown, then tell
    // Nino the sleep may go...
    IpcHandler {
        target: "lock"
        function prepareForSleep(): void {
            root.sleepComing = true;
            root.inGrace = false;
            if (!root.leaving) {
                fadeIn.stop();
                root.shown = 1;
                root.locking = true;
            }
            if (sessionLock.secure) root.reportUp();
        }
    }

    // Tell the Nino that started this lock (this folder) it's fully up...
    function reportUp() {
        Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "idle", "lockUp"]);
    }

    // Caps Lock: Qt can't tell, the keyboard LEDs in sysfs can (any
    // keyboard lit counts). Read after each key...
    Process {
        id: capsCheck
        command: ["sh", "-c", "cat /sys/class/leds/*::capslock/brightness 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.capsOn = text.split("\n").some(line => line.trim() !== "" && line.trim() !== "0")
        }
    }

    // A key from any screen: wakes the screens; in grace, unlocks; else
    // edits the password — Enter checks it (cleared at once, like
    // swaylock), Backspace drops one, Escape clears it...
    function key(event) {
        activity();
        if (inGrace) {
            unlock();
            return;
        }
        capsCheck.running = true;
        if (pam.active || leaving) return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            const typed = password;
            password = "";
            check(typed);
        } else if (event.key === Qt.Key_Backspace) {
            password = password.slice(0, -1);
        } else if (event.key === Qt.Key_Escape) {
            password = "";
        } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
            password += event.text;
        }
    }

    // A key or a pointer move: screens back on, their timer from zero...
    function activity() {
        if (sleptScreens.length > 0) wakeScreens();
        // Restart even after it fired (it stops then, so "running" is false)...
        if (setup.screensOffMs > 0 && !leaving) screensOff.restart();
    }

    // Mango's sleep_monitor: the screen goes dark, windows stay where they
    // are (disable_monitor would remove it and rearrange). The lock runs
    // its own processes: it's a program apart, with no Nino services...
    function sleepScreens() {
        const names = Quickshell.screens.map(s => s.name);
        for (const name of names) Quickshell.execDetached(["mmsg", "dispatch", "sleep_monitor," + name]);
        sleptScreens = names;
    }

    // Only the screens the lock put to sleep: toggling an awake one would
    // put it to sleep...
    function wakeScreens() {
        for (const name of sleptScreens) Quickshell.execDetached(["mmsg", "dispatch", "sleep_toggle_monitor," + name]);
        sleptScreens = [];
    }

    // A password typed: one PAM check at a time...
    function check(password) {
        if (pam.active || leaving || password === "") return;
        errorText = "";
        pam.password = password;
        if (!pam.start()) errorText = "can't start the check";
    }

    // Right password, grace or the test escape: the lock is released over
    // the overlay (same look), which then fades out. Cancelled mid-fade-in,
    // the lock never started: the overlay just fades back...
    function unlock() {
        if (leaving) return;
        leaving = true;
        fadeIn.stop();
        if (sleptScreens.length > 0) wakeScreens();
        locking = false;
        fadeOut.from = shown;
        fadeOut.start();
    }
}
