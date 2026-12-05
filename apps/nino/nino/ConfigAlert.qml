import QtQuick
import "../config"
import "../lib"

// Tells the user, with one critical notification, what reading the
// config found wrong: at startup and after every reload. Lines come from
// ConfigLoader.problems; at most `maxLines`, then "…and N more".
Item {
    id: root

    readonly property int maxLines: 5

    CommandRunner { id: runner }

    // Startup: the config was read before anything else existed...
    Component.onCompleted: send(ConfigLoader.problems)

    // Every later read (IPC reload) makes a new list...
    Connections {
        target: ConfigLoader
        function onProblemsChanged() { root.send(ConfigLoader.problems); }
    }

    function send(problems) {
        if (problems.length === 0) return;
        runner.runArgs(["notify-send", "-u", "critical", "-a", "Nino", "Nino config", body(problems)]);
    }

    // The first lines, then how many were left out...
    function body(problems) {
        const shown = problems.slice(0, maxLines);
        const left = problems.length - shown.length;
        return shown.join("\n") + (left > 0 ? `\n…and ${left} more` : "");
    }
}
