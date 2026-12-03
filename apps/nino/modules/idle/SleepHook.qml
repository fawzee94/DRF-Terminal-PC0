import QtQuick
import Quickshell
import Quickshell.Io

// Lock before sleep: holds a logind "delay" inhibitor (logind waits for it,
// up to 5 s, before any suspend — idle, lid or systemctl), watches for the
// PrepareForSleep signal, says `sleeping`, and lets sleep go once the
// owner calls lockUp() — or after `capMs`. Takes the inhibitor again on
// wake.
Item {
    id: root

    // Hold the inhibitor and watch (the Nino in charge)...
    property bool active: false
    // Longest wait for lockUp() before sleep goes anyway...
    property int capMs: 3000

    // Sleep is coming: lock now, call lockUp() once it's up...
    signal sleeping()

    // False between "sleep is coming" and wake...
    property bool holding: true

    // The lock is up: let a waiting sleep go (a lock with no sleep
    // coming changes nothing)...
    function lockUp() {
        if (!cap.running) return;
        holding = false;
        cap.stop();
    }

    // The inhibitor: held while this process runs. The loop ends with this
    // Quickshell, so a crashed Nino never keeps delaying sleep...
    Process {
        running: root.active && root.holding
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=Nino",
            "--why=lock the screen before sleep", "sh", "-c",
            "while kill -0 " + Quickshell.processId + " 2>/dev/null; do sleep 2; done"]
    }

    // logind's PrepareForSleep: "boolean true" before sleep, "false" after...
    Process {
        running: root.active
        command: ["dbus-monitor", "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"]
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("boolean true") !== -1) root.goingToSleep();
                else if (line.indexOf("boolean false") !== -1) root.holding = true;
            }
        }
    }

    Timer {
        id: cap
        interval: root.capMs
        onTriggered: root.holding = false
    }

    function goingToSleep() {
        cap.restart();
        sleeping();
    }
}
