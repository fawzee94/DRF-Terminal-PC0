import QtQuick
import Quickshell.Io
import "Launcher.js" as Launcher

// The launcher's own search service: finds files and folders under `home`
// whose name matches `query`, with fzf if it's installed, else with find
// alone. Also ranks app names with fzf, and checks which saved paths still
// exist. Owned by the launcher card, made and gone with it.
Item {
    id: root

    // Handed in...
    property string query: ""
    property string home: ""
    // Is fzf installed? Checked once, when this is made...
    property bool useFzf: false
    // A search is running, or its last lines are still going in...
    readonly property bool running: current !== null || draining
    // The matches of the current query, best first, at most `max`. Replaced,
    // never edited...
    property var items: []
    // The paths handed to checkExisting() that are still there...
    property var existing: []
    // fzf's order for the names handed to rankApps(): indexes into them...
    property var appOrder: null

    // How many matches are kept...
    readonly property int max: 50
    // Lines merged per batch: a common query prints ~50k lines in 100 ms,
    // too many to rank in one go without a visible freeze...
    readonly property int chunk: 4000
    // The process has ended but lines are still waiting...
    property bool draining: false
    // The search process running now (null: none), and the lines it has
    // printed since the last batch...
    property var current: null
    property var buffer: []
    // Has the fzf check answered? Searches wait for it...
    property bool checked: false
    // The names and query of the latest rankApps() call, and the query the
    // running one was started for...
    property var appNames: []
    property string appRankFor: ""

    // A new query: the old search is stopped and its results dropped; a new
    // one starts once typing pauses...
    onQueryChanged: {
        stop();
        items = [];
        if (query !== "") debounce.restart();
        else debounce.stop();
    }

    Component.onDestruction: stop()

    // Stop the running search; what it found so far stays...
    function stop() {
        debounce.stop();
        buffer = [];
        draining = false;
        if (current === null) return;
        const old = current;
        current = null;
        old.signal(15);
        old.destroy();
    }

    // Which of `paths` still exist (answers in `existing`)...
    function checkExisting(paths) {
        if (paths.length === 0) return;
        // `for p` walks the arguments after the script ("sh" fills $0)...
        existsCheck.command = ["sh", "-c", "for p; do [ -e \"$p\" ] && printf '%s\\n' \"$p\"; done", "sh"].concat(paths);
        existsCheck.running = true;
    }

    // fzf's order for app `names` under the current query (answers in
    // `appOrder`). Each name goes in as "index<TAB>name"; fzf matches only
    // the name and prints the lines back best first...
    function rankApps(names) {
        appOrder = null;
        appNames = names;
        // One at a time: a run still going reruns for this query when done...
        if (!useFzf || query === "" || appRank.running) return;
        appRankFor = query;
        appRank.command = ["sh", "-c",
            "q=$1; shift; printf '%s\\n' \"$@\" | fzf --filter \"$q\" --delimiter '\\t' --nth 2",
            "sh", query].concat(names.map((n, i) => i + "\t" + n));
        appRank.running = true;
    }

    // Start a search for the current query...
    function start() {
        buffer = [];
        current = runner.createObject(root, { command: commandFor(query) });
        current.running = true;
    }

    // The search command. The query is an argument, never part of a shell
    // line. find's glob characters are escaped so they match themselves.
    // With fzf it's a pipeline under sh: stopping kills only sh, so find and
    // fzf are started with "die when your parent dies" (setpriv, lore.md L78)...
    function commandFor(q) {
        if (useFzf)
            return ["sh", "-c",
                "setpriv --pdeathsig KILL find \"$1\" -printf '%y\\t%p\\n' 2>/dev/null"
                + " | setpriv --pdeathsig KILL fzf --filter \"$2\" --delimiter / --nth -1 | head -n " + max,
                "sh", home, q];
        return ["find", home, "-iname", "*" + Launcher.globEscape(q) + "*", "-printf", "%y\\t%p\\n"];
    }

    // Move the next waiting lines into `items`: fzf's order kept as is,
    // find's ranked, never more than `max`...
    function flush() {
        const lines = buffer.slice(0, chunk);
        buffer = buffer.slice(chunk);
        if (current === null && buffer.length === 0) draining = false;
        if (lines.length === 0) return;
        const next = useFzf ? items.concat(Launcher.pathItems(lines.join("\n"))).slice(0, max)
            : Launcher.keepBest(items, lines, query, max);
        // Handed on only when it changed: every new list redraws the card...
        if (!Launcher.sameItems(next, items)) items = next;
    }

    // One search process; a fresh one per query, so a stopped one can't
    // hand in late lines (`proc !== current` drops them)...
    Component {
        id: runner
        Process {
            id: proc
            stdout: SplitParser {
                onRead: line => { if (proc === root.current) root.buffer.push(line); }
            }
            // Done by itself: gone, its waiting lines still go in...
            onExited: if (proc === root.current) {
                root.current = null;
                root.draining = root.buffer.length > 0;
                proc.destroy();
            }
        }
    }

    // Typing has paused: search...
    Timer {
        id: debounce
        interval: 150
        onTriggered: root.checked ? root.start() : restart()
    }

    // While a search runs, its lines go into the list in small batches...
    Timer {
        interval: 16
        repeat: true
        running: root.running
        onTriggered: root.flush()
    }

    // Is fzf installed?
    Process {
        running: true
        command: ["sh", "-c", "command -v fzf"]
        onExited: code => {
            root.useFzf = code === 0;
            root.checked = true;
        }
    }

    Process {
        id: existsCheck
        stdout: StdioCollector {
            onStreamFinished: root.existing = text.split("\n").filter(p => p !== "")
        }
    }

    Process {
        id: appRank
        stdout: StdioCollector { id: appRankOut }
        // An answer for an older query is dropped and the latest one asked...
        onExited: {
            if (root.appRankFor === root.query)
                root.appOrder = appRankOut.text.split("\n").filter(l => l !== "").map(l => parseInt(l));
            else root.rankApps(root.appNames);
        }
    }
}
