import QtQuick
import Quickshell

// Runs a shell command line and forgets it — nothing waits for it or reads
// its output. Reusable: the command is handed in.
QtObject {
    // Run `command` through sh ("" = nothing). Detached: it keeps running
    // even if Nino quits...
    function run(command) {
        if (command !== "") Quickshell.execDetached(["sh", "-c", command]);
    }
}
