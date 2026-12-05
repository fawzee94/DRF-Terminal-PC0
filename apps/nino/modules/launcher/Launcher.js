// Launcher: what the launcher card lists — rows from the desktop entries,
// search ranking, commands, the recents and command history. Pure functions.
//
// An item is { kind, id, action, name, icon }: kind "app", "folder" or
// "file" (id the path), "command" (id the command), or "maths" (below);
// for apps id is the desktop entry's id, action "" for the app itself or
// the action's id.
// A sum is kind "maths": id the expression, name its result.
// A recent is the same without name and icon: { kind, id, action }.

// Characters that start a new word in a name ("GNU Image", "Vivaldi — New")...
const wordBreaks = " -—._";
// The kinds grouped while typing, in this order, and their labels...
const kinds = ["app", "folder", "file"];
const labels = { app: "apps", folder: "folders", file: "files" };
// Items per group...
const perGroup = 3;

// Every shown app, then each of its actions as its own row ("App — Action").
// `apps` are plain { id, name, icon, noDisplay, actions: [{ id, name, icon }] }...
function rowsFrom(apps) {
    const rows = [];
    for (const app of apps) {
        if (app.noDisplay) continue;
        rows.push(item(app.id, "", app.name, app.icon));
        for (const action of app.actions)
            rows.push(item(app.id, action.id, `${app.name} — ${action.name}`, action.icon || app.icon));
    }
    return rows;
}

// The items matching what's typed, best first, then A→Z. Nothing typed →
// nothing (the card shows recents instead)...
function search(items, query) {
    if (query === "") return [];
    return items
        .map(i => ({ item: i, rank: matchRank(i.name, query) }))
        .filter(m => m.rank !== -1)
        .sort((a, b) => a.rank - b.rank || a.item.name.localeCompare(b.item.name))
        .map(m => m.item);
}

// What the list shows while typing: the best item of every kind on top,
// then up to 3 of each kind under a label, then all the rest, best first.
// `byKind` = { app, folder, file } item lists. `ranked`: each list is
// already in order (fzf's); otherwise sorted by match, then A→Z. At most
// `max` items (labels don't count)...
function layout(byKind, query, max, ranked) {
    const lists = kinds.map(k => (ranked ? byKind[k] : bestOf(byKind[k], query, byKind[k].length)));
    const heads = lists.map(l => l.slice());
    const shown = [];
    // The header: the best kind's first item; a tie goes to the earlier kind...
    const top = bestHead(heads, query, false);
    if (top === -1) return [];
    shown.push(heads[top].shift());
    // Up to 3 of each kind, under the kind's label...
    kinds.forEach((k, i) => {
        if (heads[i].length === 0) return;
        shown.push({ kind: "label", id: "", action: "", name: labels[k], icon: "" });
        for (const one of heads[i].splice(0, perGroup)) shown.push(one);
    });
    // The rest, kinds merged best first, each kind's own order kept...
    for (let i = bestHead(heads, query, !ranked); i !== -1; i = bestHead(heads, query, !ranked))
        shown.push(heads[i].shift());
    return capItems(shown, max);
}

// The positions of the entries that can be selected (not labels)...
function selectable(list) {
    const at = [];
    list.forEach((e, i) => { if (e.kind !== "label") at.push(i); });
    return at;
}

// A new list of the best `max` items: by match, then A→Z...
function bestOf(items, query, max) {
    return items
        .map(i => ({ item: i, rank: tier(i.name, query) }))
        .sort((a, b) => a.rank - b.rank || a.item.name.localeCompare(b.item.name))
        .slice(0, max)
        .map(m => m.item);
}

// bestOf(items + the items of find's `lines`), but fast for a huge batch:
// only lines in the tiers that can still make the best `max` are turned
// into items and sorted...
function keepBest(items, lines, query, max) {
    // How many of the kept items and the new lines sit in each tier...
    const counts = [0, 0, 0, 0];
    for (const i of items) counts[tier(i.name, query)]++;
    const tiers = lines.map(l => tier(baseName(l), query));
    for (const t of tiers) counts[t]++;
    // The worst tier still needed to fill `max`...
    let needed = 0;
    for (let seen = counts[0]; seen < max && needed < 3; seen += counts[++needed]);
    const fresh = lines.filter((l, i) => tiers[i] <= needed);
    return bestOf(items.concat(pathItems(fresh.join("\n"))), query, max);
}

// Do the two lists hold the same things in the same order?
function sameItems(a, b) {
    return a.length === b.length && a.every((x, i) => sameRef(x, b[i]));
}

// find's "%y\t%p" lines (type, path) → folder and file items...
function pathItems(text) {
    const found = [];
    for (const line of text.split("\n")) {
        const tab = line.indexOf("\t");
        if (tab < 1 || tab === line.length - 1) continue;
        const p = line.slice(tab + 1);
        found.push({ kind: line[0] === "d" ? "folder" : "file", id: p, action: "", name: baseName(p), icon: "" });
    }
    return found;
}

// Can a file search for `query` be skipped? Yes when the last finished
// one, for `emptyQuery`, found nothing and `query` only adds to its end:
// more text never finds more (fzf and find both narrow). Not with fzf's
// OR (|) or NOT (!), where more text can find more...
function canSkip(emptyQuery, query) {
    if (!emptyQuery) return false;
    if (/[|!]/.test(emptyQuery + query)) return false;
    return query.startsWith(emptyQuery);
}

// The query with find's glob characters (* ? [ \) made literal...
function globEscape(query) {
    return query.replace(/[*?[\\]/g, "\\$&");
}

// A command typed after ">" (its first non-space character), trimmed, and
// whether it's private (a space before the ">" — never saved). null when
// what's typed isn't a command...
function commandOf(text) {
    // (no trimStart: QML's JS engine lacks it, lore.md L79)...
    const start = text.replace(/^\s+/, "");
    if (start[0] !== ">") return null;
    return { command: start.slice(1).trim(), private: start.length !== text.length };
}

// A command as a list item, or null for an empty one...
function commandItem(command) {
    if (command === "") return null;
    return { kind: "command", id: command, action: "", name: command, icon: "" };
}

// Past commands (newest first) matching `command`: starting with it, then
// containing it, case-insensitive; the typed one itself left out. Nothing
// typed → all of them...
function commandMatches(history, command) {
    const q = command.toLowerCase();
    const others = history.filter(h => h !== command);
    const starts = others.filter(h => h.toLowerCase().startsWith(q));
    const contains = others.filter(h => !h.toLowerCase().startsWith(q) && h.toLowerCase().indexOf(q) !== -1);
    return starts.concat(contains).map(commandItem).filter(i => i !== null);
}

// The list in command mode: what's typed on top, then the matching history
// under its label. Nothing typed: just the history (its newest on top)...
function commandLayout(command, history) {
    const matches = commandMatches(history, command);
    const header = commandItem(command);
    if (header === null) return matches;
    if (matches.length === 0) return [header];
    return [header, { kind: "label", id: "", action: "", name: "history", icon: "" }].concat(matches);
}

// Where a new list's selection starts: its first entry, or none (−1) when
// it's empty or when ">" has nothing after it — so Enter can't re-run the
// newest past command by accident...
function startSelection(list, cmd) {
    if (list.length === 0 || (cmd !== null && cmd.command === "")) return -1;
    return 0;
}

// What an empty list says instead ("" while anything's shown): a hint
// with nothing typed, then "Searching…" until every search has answered...
function placeholder(shownCount, query, searching) {
    if (shownCount > 0) return "";
    if (query === "") return "Type to search";
    return searching ? "Searching…" : "No results";
}

// Runs `argv` and tells the user only if it failed (`title`, the
// notification's, says what failed): a bash script, started
// detached so it outlives the card, waits for the end. Only the last 5
// lines of errors are kept (a chatty app can't fill memory), minus the
// noise `bash -ic` prints (job control, and "exit" when a script exits). Exit 1–128 notifies; 0 is
// fine, above 128 was a signal (killed, logout). Arguments go in as
// arguments, never pasted into the script...
const watchScript = 'title=$1; shift\n'
    + 'err=$("$@" 2>&1 >/dev/null | grep -v -E "no job control in this shell|cannot set terminal process group|^exit$"'
    + ' | tail -n 5; exit "${PIPESTATUS[0]}")\n'
    + 'code=$?\n'
    + '[ "$code" -ge 1 ] && [ "$code" -le 128 ] || exit 0\n'
    + 'last=$(printf "%s\\n" "$err" | tail -n 1)\n'
    + 'notify-send -a Nino "$title" "exit $code${last:+: $last}"\n';

function watched(argv, title) {
    return ["bash", "-c", watchScript, "nino-launcher", title].concat(argv);
}

// The field's text for a command (Tab), keeping a private one private...
function commandText(command, isPrivate) {
    return (isPrivate ? " >" : ">") + command;
}

// A new history with `command` first (its older copy removed), cut to `max`...
function withCommand(history, command, max) {
    return [command].concat(history.filter(h => h !== command)).slice(0, max);
}

// The history file's text → its commands; anything unreadable is dropped...
function parseHistory(text) {
    let data;
    try { data = JSON.parse(text); } catch (e) { return []; }
    if (!Array.isArray(data)) return [];
    return data.filter(h => typeof h === "string");
}

// The query as a maths item — its result as the name — or null when it
// isn't a sum. Maths (Maths.js) is handed in: a JS file importing another
// breaks the node self-check (lore.md L39)...
function mathsItem(query, Maths) {
    const value = Maths.evaluate(query);
    if (value === null) return null;
    return { kind: "maths", id: query.trim(), action: "", name: Maths.format(value), icon: "" };
}

// A new recents list with `item` first (its older copy removed), cut to `max`...
function withRecent(recents, chosen, max) {
    const ref = refOf(chosen);
    const others = recents.filter(r => !sameRef(r, ref));
    return [ref].concat(others).slice(0, max);
}

// The items the recents point at, newest first. Apps come from `items`
// (uninstalled ones skipped), paths only if in `existing`, sums worked
// out again with Maths (handed in)...
function recentItems(recents, items, Maths, existing) {
    return recents
        .map(r => recentItem(r, items, Maths, existing))
        .filter(i => i !== undefined && i !== null);
}

// The recents file's text → a list of recents; anything unreadable is
// dropped (a bad file is an empty list, never an error)...
function parseRecents(text) {
    let data;
    try { data = JSON.parse(text); } catch (e) { return []; }
    if (!Array.isArray(data)) return [];
    return data.filter(isRef).map(refOf);
}

// 0 the name starts with the query, 1 a word in it does, 2 it's anywhere,
// −1 no match. Case doesn't matter...
function matchRank(name, query) {
    const n = name.toLowerCase();
    const q = query.toLowerCase();
    const at = n.indexOf(q);
    if (at === -1) return -1;
    if (at === 0) return 0;
    for (let i = n.indexOf(q, 1); i !== -1; i = n.indexOf(q, i + 1))
        if (wordBreaks.indexOf(n[i - 1]) !== -1) return 1;
    return 2;
}

// A recent → its item, or undefined/null when it's gone...
function recentItem(r, items, Maths, existing) {
    if (r.kind === "maths") return mathsItem(r.id, Maths);
    if (r.kind === "command") return commandItem(r.id);
    if (r.kind === "folder" || r.kind === "file")
        return existing.indexOf(r.id) === -1 ? null
            : { kind: r.kind, id: r.id, action: "", name: baseName(r.id), icon: "" };
    return items.find(i => sameRef(i, r));
}

// The kind whose first item is best (lowest tier; with `byName`, then
// A→Z; then the earlier kind), or −1 when every list is empty...
function bestHead(heads, query, byName) {
    let best = -1;
    heads.forEach((h, i) => {
        if (h.length === 0) return;
        if (best === -1) { best = i; return; }
        const a = h[0], b = heads[best][0];
        const diff = tier(a.name, query) - tier(b.name, query)
            || (byName ? a.name.localeCompare(b.name) : 0);
        if (diff < 0) best = i;
    });
    return best;
}

// The list cut after `max` items, labels not counted (a label left with
// nothing after it is dropped)...
function capItems(list, max) {
    const out = [];
    let count = 0;
    for (const e of list) {
        if (e.kind !== "label") {
            if (count === max) break;
            count++;
        }
        out.push(e);
    }
    while (out.length > 0 && out[out.length - 1].kind === "label") out.pop();
    return out;
}

// matchRank as a sort key: no plain match (an fzf fuzzy one) sorts last...
function tier(name, query) {
    const r = matchRank(name, query);
    return r === -1 ? 3 : r;
}

// The last part of a path...
function baseName(p) {
    return p.slice(p.lastIndexOf("/") + 1);
}

// One list row...
function item(id, action, name, icon) {
    return { kind: "app", id: id, action: action, name: name, icon: icon || "" };
}

// What a recent keeps of an item...
function refOf(i) {
    return { kind: i.kind, id: i.id, action: i.action };
}

// Do these point at the same thing?
function sameRef(a, b) {
    return a.kind === b.kind && a.id === b.id && a.action === b.action;
}

// A well-formed recent from the file?
function isRef(r) {
    return r !== null && typeof r === "object" && typeof r.kind === "string"
        && typeof r.id === "string" && typeof r.action === "string";
}

function runSelfCheck() {
    const names = items => items.map(i => i.name);
    // How well a name matches: start, a word's start, anywhere, no match...
    assertEqual([matchRank("Firefox", "fi"), matchRank("GNU Image", "im"), matchRank("Profile", "fi"),
        matchRank("Foot", "zz"), matchRank("FIREFOX", "Fi")], [0, 1, 2, -1, 0], "match rank");
    // Apps → rows: hidden apps skipped, each action its own row...
    const apps = [
        { id: "firefox", name: "Firefox", icon: "firefox", noDisplay: false, actions: [] },
        { id: "profile", name: "Profile", icon: "", noDisplay: false, actions: [] },
        { id: "files", name: "Files", icon: "folder", noDisplay: false, actions: [] },
        { id: "hidden", name: "Hidden", icon: "", noDisplay: true, actions: [] },
        { id: "vivaldi", name: "Vivaldi", icon: "vivaldi", noDisplay: false, actions: [
            { id: "new-window", name: "New Window", icon: "" },
            { id: "new-private-window", name: "New Private Window", icon: "" }] }
    ];
    const rows = rowsFrom(apps);
    assertEqual(names(rows), ["Firefox", "Profile", "Files", "Vivaldi", "Vivaldi — New Window",
        "Vivaldi — New Private Window"], "rows from apps");
    assertEqual([rows[4].kind, rows[4].id, rows[4].action, rows[4].icon], ["app", "vivaldi", "new-window", "vivaldi"],
        "an action row keeps its app's id, and its app's icon when it has none");
    // Search: rank, then A→Z; nothing typed or nothing found → nothing...
    assertEqual(names(search(rows, "fi")), ["Files", "Firefox", "Profile"], "search ranks then sorts");
    assertEqual([search(rows, "").length, search(rows, "zzz").length], [0, 0], "empty or no match");
    assertEqual(names(search(rows, "priv")), ["Vivaldi — New Private Window"], "action by its own name");
    assertEqual(names(search(rows, "viv")), ["Vivaldi", "Vivaldi — New Private Window", "Vivaldi — New Window"],
        "actions by their app's name");
    // Recents: newest first, a repeat moves up, at most `max`, input untouched...
    const ref = (id, action) => ({ kind: "app", id: id, action: action || "" });
    const before = Object.freeze([ref("files"), ref("firefox")]);
    assertEqual(withRecent(before, rows[0], 10), [ref("firefox"), ref("files")], "a repeat moves to the top");
    assertEqual(before, [ref("files"), ref("firefox")], "the old list is unchanged");
    const full = Array.from({ length: 10 }, (_, i) => ref("a" + i));
    assertEqual(withRecent(full, rows[1], 10).length, 10, "kept to max");
    assertEqual(withRecent(full, rows[1], 10)[9], ref("a8"), "the oldest drops");
    // Recents → rows: gone apps skipped, the order kept...
    assertEqual(names(recentItems([ref("vivaldi", "new-window"), ref("gone"), ref("files")], rows, null, [])),
        ["Vivaldi — New Window", "Files"], "recent items");
    // A bad recents file is an empty list; bad elements are dropped...
    assertEqual(["", "{", "{}", "[1,{\"id\":2}]"].map(parseRecents), [[], [], [], []], "bad recents");
    assertEqual(parseRecents(JSON.stringify([ref("files"), { kind: "app", id: "x" }])), [ref("files")], "good recents");
    // A sum becomes a maths item (Maths handed in; a stub here)...
    const stub = { evaluate: t => (t.trim() === "12*7.5" ? 90 : null), format: v => String(v) };
    assertEqual(mathsItem(" 12*7.5 ", stub), { kind: "maths", id: "12*7.5", action: "", name: "90", icon: "" }, "maths item");
    assertEqual(mathsItem("fi", stub), null, "not maths");
    // find's "%y\t%p" lines → folder and file items; junk lines skipped...
    assertEqual(pathItems("d\t/h/Nino\nf\t/h/a/nino.json\n\nbad\n"), [
        { kind: "folder", id: "/h/Nino", action: "", name: "Nino", icon: "" },
        { kind: "file", id: "/h/a/nino.json", action: "", name: "nino.json", icon: "" }], "path items");
    // Glob characters taken literally by find...
    assertEqual([globEscape("a*b?[c\\"), globEscape("nino")], ["a\\*b\\?\\[c\\\\", "nino"], "glob escape");
    // Layout: header = best of all (a tie goes to the app), groups of 3, the rest...
    const app = n => item(n.toLowerCase(), "", n, "");
    const path = (kind, n) => ({ kind: kind, id: "/h/" + n, action: "", name: n, icon: "" });
    const folders = ["nino-old", "Nino"].map(n => path("folder", n));
    const files = ["a-nino.txt", "nino.md", "nino.json"].map(n => path("file", n));
    const shownNames = list => list.map(e => (e.kind === "label" ? `"${e.name}"` : e.name));
    assertEqual(shownNames(layout({ app: [app("Nino Docs")], folder: folders, file: files }, "nino", 50, false)),
        ["Nino Docs", "\"folders\"", "Nino", "nino-old", "\"files\"", "nino.json", "nino.md", "a-nino.txt"],
        "a tie goes to the app; an emptied group has no label");
    assertEqual(shownNames(layout({ app: [app("Docs Nino")], folder: folders, file: files }, "nino", 50, false)),
        ["Nino", "\"apps\"", "Docs Nino", "\"folders\"", "nino-old", "\"files\"", "nino.json", "nino.md", "a-nino.txt"],
        "a better folder beats the app");
    const five = [1, 2, 3, 4, 5].map(i => path("file", "nino" + i));
    assertEqual(shownNames(layout({ app: [], folder: [], file: five }, "nino", 50, false)),
        ["nino1", "\"files\"", "nino2", "nino3", "nino4", "nino5"], "the rest after the groups, no label");
    const many = Array.from({ length: 200 }, (_, i) => path("file", "nino" + String(i).padStart(3, "0")));
    const capped = layout({ app: [], folder: [], file: many }, "nino", 50, false);
    assertEqual(selectable(capped).length, 50, "50 items at most, labels not counted");
    assertEqual(shownNames(layout({ app: [], folder: [], file: [path("file", "b-nino"), path("file", "a-nino")] },
        "nino", 50, true)), ["b-nino", "\"files\"", "a-nino"], "ranked (fzf) keeps the given order");
    assertEqual(selectable([{ kind: "label" }, app("A"), { kind: "label" }, app("B")]), [1, 3], "selectable");
    // bestOf: the best few, a new list...
    const thousand = Object.freeze(Array.from({ length: 1000 }, (_, i) => path("file", "x nino" + (999 - i))));
    const best = bestOf(thousand, "nino", 50);
    assertEqual([best.length, best[0].name, thousand[0].name], [50, "x nino0", "x nino999"], "bestOf");
    // keepBest: the same answer as bestOf over everything, without sorting
    // the lines that can't make it...
    const lines = Array.from({ length: 3000 }, (_, i) => (i % 7 ? "f" : "d") + "\t/h/" + ["x", "an", "ba", "a"][i % 4] + (i * 7919 % 3001));
    const keptBefore = Object.freeze(bestOf(pathItems(lines.slice(0, 40).join("\n")), "a", 50));
    assertEqual(keepBest(keptBefore, lines.slice(40), "a", 50),
        bestOf(keptBefore.concat(pathItems(lines.slice(40).join("\n"))), "a", 50), "keepBest equals bestOf");
    assertEqual(keepBest([], ["bad", ""], "a", 50), [], "keepBest skips junk lines");
    // sameItems: the same things in the same order?
    const pa = path("file", "a"), pb = path("file", "b");
    assertEqual([sameItems([pa, pb], [path("file", "a"), path("file", "b")]), sameItems([pa, pb], [pb, pa]),
        sameItems([pa], [pa, pb]), sameItems([], [])], [true, false, false, true], "sameItems");
    // Recents of every kind; a gone path or a dead sum skipped...
    const recentsAll = [{ kind: "maths", id: "12*7.5", action: "" }, { kind: "file", id: "/gone", action: "" },
        { kind: "folder", id: "/h/Nino", action: "" }, ref("files")];
    assertEqual(names(recentItems(recentsAll, rows, stub, ["/h/Nino"])), ["90", "Nino", "Files"], "recents, all kinds");
    // Commands: ">" first (after any spaces); a space before it keeps it private...
    assertEqual([commandOf(">pkill steam"), commandOf("> pkill steam "), commandOf(" >export X=1")],
        [{ command: "pkill steam", private: false }, { command: "pkill steam", private: false },
            { command: "export X=1", private: true }], "command of");
    assertEqual([commandOf(">"), commandOf(">   "), commandOf(">2+2")],
        [{ command: "", private: false }, { command: "", private: false }, { command: "2+2", private: false }],
        "empty command, a sum after >");
    assertEqual([commandOf("pkill"), commandOf("2+2"), commandOf("")], [null, null, null], "not commands");
    assertEqual([commandItem(""), commandItem("ls")],
        [null, { kind: "command", id: "ls", action: "", name: "ls", icon: "" }], "command item");
    // Past commands: starts with, then contains, newest first; the typed one left out...
    const hist = Object.freeze(["pkill stremio", "echo pkill", "ls", "pkill steam"]);
    assertEqual(names(commandMatches(hist, "pkill st")), ["pkill stremio", "pkill steam"], "matches start");
    assertEqual(names(commandMatches(hist, "pkill")), ["pkill stremio", "pkill steam", "echo pkill"], "then contains");
    assertEqual(names(commandMatches(hist, "PKILL")), ["pkill stremio", "pkill steam", "echo pkill"], "any case");
    assertEqual(names(commandMatches(["ls", "lsblk"], "ls")), ["lsblk"], "the typed one left out");
    assertEqual(names(commandMatches(hist, "")), hist, "nothing typed: all");
    assertEqual(names(commandLayout("pkill st", hist)), ["pkill st", "history", "pkill stremio", "pkill steam"],
        "command layout");
    assertEqual([names(commandLayout("zzz", hist)), names(commandLayout("", ["a", "b"]))], [["zzz"], ["a", "b"]],
        "no matches: no label; nothing typed: just history");
    // History: newest first, a repeat moves up, at most max, input untouched...
    const h2 = Object.freeze(["a", "b"]);
    assertEqual([withCommand(h2, "b", 100), h2], [["b", "a"], ["a", "b"]], "with command");
    assertEqual(withCommand(Array.from({ length: 101 }, (_, i) => "c" + i), "new", 100).length, 100, "history max");
    assertEqual(["{", "{}", "[1]"].map(parseHistory).concat([parseHistory('["a",2,"b"]')]), [[], [], [], ["a", "b"]],
        "parse history");
    assertEqual(names(recentItems([{ kind: "command", id: "ls", action: "" }], rows, null, [])), ["ls"],
        "a command in recents");
    // Nothing selected for ">" alone (Enter must not re-run the newest)...
    assertEqual([startSelection([1, 2], { command: "", private: false }), startSelection([1, 2], { command: "ls", private: false }),
        startSelection([1, 2], null), startSelection([], null)], [-1, 0, 0, -1], "start selection");
    // Tab keeps a private command private...
    assertEqual([commandText("ls", false), commandText("ls", true)], [">ls", " >ls"], "command text");
    // An empty list says why: nothing typed, still searching, or nothing found...
    assertEqual([placeholder(0, "", false), placeholder(0, "zz", true), placeholder(0, "zz", false), placeholder(2, "zz", true)],
        ["Type to search", "Searching…", "No results", ""], "placeholder");
    // After a query with no files, one that only adds to its end can't
    // find any — unless fzf's OR (|) or NOT (!) is in either...
    assertEqual([canSkip("zzq", "zzqx"), canSkip("zzq", "zzq"), canSkip("zzq", "zz"), canSkip("zzq", "azzq"),
        canSkip("zzq", "zzq | fire"), canSkip("zzq !a", "zzq !ab"), canSkip("", "a"), canSkip(null, "a")],
        [true, true, false, false, false, false, false, false], "can skip");
    // A watched run: bash runs the script, then the title, then argv as is...
    const run = watched(["xdg-open", "/a b"], "File launch failed: a b");
    assertEqual([run[0], run[1], run.slice(3)], ["bash", "-c", ["nino-launcher", "File launch failed: a b", "xdg-open", "/a b"]], "watched run");
    console.log("Launcher self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Launcher self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
