import QtQuick
import Quickshell
import Quickshell.Io
import "Launcher.js" as Launcher

// The launcher's own search service: finds files and folders under `home`
// whose name matches `query`, with fzf if it's installed, else with find
// alone. With fzf, home is walked once (on the first query) into a temp
// file in `tempDir`, and every search filters that list; the file goes
// with the card. Also ranks app names with fzf, and checks which saved paths still
// exist. Owned by the launcher card, made and gone with it.
Item {
    id: root

    // Handed in...
    property string query: ""
    property string home: ""
    // Where the walked list goes (RAM: the runtime folder)...
    property string tempDir: "/tmp"
    // Walks home once into walkFile (find dies with sh, lore.md L78). Done
    // when the file has something in it (find exits non-zero on any
    // unreadable folder, so its code says nothing); a failed walk falls
    // back to find per search...
    Process {
        id: walker
        command: ["sh", "-c", "setpriv --pdeathsig KILL find \"$1\" -printf '%y\\t%p\\n' 2>/dev/null > \"$2\"; [ -s \"$2\" ]",
            "sh", root.home, root.walkFile]
        onExited: code => {
            if (code === 0) root.walked = true;
            else root.useFzf = false;
            // The query waiting for the walk searches now...
            if (root.searchedFor !== "") root.start();
        }
    }

    // Is fzf installed? Checked once, when this is made...
    property bool useFzf: false
    // A search is running, or its last lines are still going in...
    readonly property bool running: current !== null || draining
    // Results may still come: typing hasn't paused yet, a search runs,
    // or the fzf check hasn't answered...
    readonly property bool busy: query !== "" && (!checked || debounce.running || running || walker.running)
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
    // The query the running search is for ("" once stopped), and the last
    // finished one that found nothing (a longer one can skip searching)...
    property string searchedFor: ""
    property string emptyFor: ""
    // The walked list: its file (named now, so it can be removed even if
    // the walk is cut short), and whether it's complete...
    readonly property string walkFile: `${tempDir}/nino-launcher-walk-${Date.now()}-${Math.floor(Math.random() * 1e6)}.txt`
    property bool walked: false

    // A new query: the old search is stopped and its results dropped; a new
    // one starts once typing pauses...
    onQueryChanged: {
        stop();
        items = [];
        // Nothing found for a shorter form of it: nothing to find now...
        if (Launcher.canSkip(emptyFor, query)) return;
        if (query !== "") debounce.restart();
        else debounce.stop();
    }

    // Gone with the card: the search stops, the walked list is removed...
    Component.onDestruction: {
        stop();
        Quickshell.execDetached(["rm", "-f", walkFile]);
    }

    // A search ran to its end (not stopped) and found nothing: remember it...
    onRunningChanged: if (!running && searchedFor !== "" && items.length === 0) emptyFor = searchedFor


    // Stop the running search; what it found so far stays...
    function stop() {
        searchedFor = "";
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
        searchedFor = query;
        buffer = [];
        // With fzf, the walk comes first (once); it calls back here when done...
        if (useFzf && !walked) {
            if (!walker.running) walker.running = true;
            return;
        }
        current = runner.createObject(root, { command: commandFor(query) });
        current.running = true;
    }

    // The search command. The query is an argument, never part of a shell
    // line. find's glob characters are escaped so they match themselves.
    // With fzf it filters the walked list, under sh: stopping kills only
    // sh, so fzf is started with "die when your parent dies" (setpriv,
    // lore.md L78)...
    function commandFor(q) {
        if (useFzf)
            return ["sh", "-c",
                "setpriv --pdeathsig KILL fzf --filter \"$2\" --delimiter / --nth -1 < \"$1\" | head -n " + max,
                "sh", walkFile, q];
        return ["find", home, "-iname", "*" + Launcher.globEscape(q) + "*", "-printf", "%y\\t%p\\n"];
    }

    // Move the next waiting lines into `items`: fzf's order kept as is,
    // find's ranked, never more than `max`...
    function flush() {
        const lines = buffer.slice(0, chunk);
        buffer = buffer.slice(chunk);
        if (lines.length > 0) {
            const next = useFzf ? items.concat(Launcher.pathItems(lines.join("\n"))).slice(0, max)
                : Launcher.keepBest(items, lines, query, max);
            // Handed on only when it changed: every new list redraws the card...
            if (!Launcher.sameItems(next, items)) items = next;
        }
        // Done only once the last lines are in `items` (a search ending
        // with nothing in them is remembered as "found nothing")...
        if (current === null && buffer.length === 0) draining = false;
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
            // `draining` before `current`: `running` never blinks false
            // while lines still wait (a blink read as "found nothing")...
            onExited: if (proc === root.current) {
                root.draining = root.buffer.length > 0;
                root.current = null;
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
