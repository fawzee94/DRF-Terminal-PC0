import QtQuick
import Quickshell
import Quickshell.Io

// Ends this Quickshell process on request. Qt.quit() and Qt.exit() do
// nothing in Quickshell 0.3.2 (no receivers — lore.md), so this asks
// `qs kill` to stop our own process id.
// Reusable: no project config.
QtObject {
    // The one-shot `qs kill --pid <us>` command...
    property Process killer: Process {
        command: ["qs", "kill", "--pid", String(Quickshell.processId)]
    }

    // Exit now...
    function exit() {
        killer.running = true;
    }
}
