// Mango's state as plain data: read one `mmsg watch all-monitors` line,
// pick the monitors a view shows, step a layout cycle. Pure functions.

// One stream line → { monitors: [{ name, focused, layout, tags }] }, keeping
// only what the views show (no window titles). null = not a mango line...
function parse(line) {
    let data;
    try { data = JSON.parse(line); } catch (e) { return null; }
    if (!data || !Array.isArray(data.monitors)) return null;
    if (!data.monitors.every(m => m && Array.isArray(m.tags))) return null;
    return { monitors: data.monitors.map(monitorOf) };
}

// Same picture for the views? (null never equals a state)...
function sameState(a, b) {
    return a !== null && b !== null && JSON.stringify(a) === JSON.stringify(b);
}

// The monitors a view shows for its `monitor` option: "nino" (the screen
// Nino is on), "focused", "all" (only if allowed, else as "nino") or a
// name. Nothing found → []...
function monitorsFor(state, option, ninoScreen, allowAll) {
    if (!state) return [];
    if (option === "all" && allowAll) return state.monitors.slice();
    if (option === "focused") return state.monitors.filter(m => m.focused);
    const name = option === "nino" || option === "all" ? ninoScreen : option;
    return state.monitors.filter(m => m.name === name);
}

// The layout name after `current` (a symbol, as mango reports it) in
// `cycle` (names; empty = all, mango's order). Not in it → the first...
function nextLayout(current, cycle, layouts) {
    const names = layouts.map(l => l.name);
    // Config lists can arrive array-like, not real arrays (lore.md L8)...
    const list = cycle.length > 0 ? Array.from(cycle).filter(n => names.indexOf(n) !== -1) : names;
    if (list.length === 0) return "";
    const match = layouts.find(l => l.symbol === current);
    const at = list.indexOf(match ? match.name : current);
    // Not found is -1, so -1 + 1 lands on the first too...
    return list[(at + 1) % list.length];
}

// Names in `cycle` mango doesn't have (none while layouts aren't read)...
function unknownLayouts(cycle, layouts) {
    if (layouts.length === 0) return [];
    const names = layouts.map(l => l.name);
    return Array.from(cycle).filter(n => names.indexOf(n) === -1);
}

// The text for a layout: the author's glyph by symbol, else by name, else
// mango's own symbol...
function glyphFor(symbol, layouts, glyphs) {
    if (glyphs[symbol] !== undefined) return glyphs[symbol];
    const match = layouts.find(l => l.symbol === symbol);
    if (match && glyphs[match.name] !== undefined) return glyphs[match.name];
    return symbol;
}

// The tag view's items: each monitor's tags in order, one item per tag
// ({ key: "<monitor>:<tag index>", data: { monitor, tag } }), and between
// two monitors the user's `separator` (false / null: none)...
function tagItems(monitors, separator) {
    const list = [];
    monitors.forEach((m, g) => {
        if (g > 0 && separator) list.push({ key: `sep:${m.name}`, separator: separator });
        for (const tag of m.tags) list.push({ key: `${m.name}:${tag.index}`, data: { monitor: m.name, tag: tag } });
    });
    return list;
}

// `mmsg watch all-clients` line → [{ id, app, title, monitor, tags,
// focused, urgent, visible, scratchpad }]. null = not a windows line...
function parseWindows(line) {
    let data;
    try { data = JSON.parse(line); } catch (e) { return null; }
    if (!data || !Array.isArray(data.clients)) return null;
    if (!data.clients.every(c => c && Array.isArray(c.tags))) return null;
    return data.clients.map(windowOf);
}

// Faded: a hidden scratchpad, or a tag-0 window while the special tag is
// hidden. On screen they look like any other window...
function isDimmed(w) {
    return (w.scratchpad || isTagZero(w)) && !w.visible;
}

// A list entry's text: the title, or the app when the title is empty or a
// path (terminals often show just "~")...
function windowText(w) {
    const first = w.title.charAt(0);
    return w.title === "" || first === "/" || first === "~" ? w.app : w.title;
}

// The windows a view shows, on the monitors `option` picks (as
// monitorsFor). Scope "monitor": each monitor's own windows, then the
// hidden scratchpads and hidden tag-0 windows — from any monitor, they
// come up wherever asked (with "all": once, in a last group). Scope "tag":
// only the monitor's active tags plus its shown tag-0 windows. Sorted by
// tag (tag 0 after 9, no tag last), then mango's order...
function windowsFor(windows, state, option, ninoScreen, scope) {
    if (!windows || !state) return [];
    const sorted = list => list.slice().sort((a, b) => windowOrder(a, windows) - windowOrder(b, windows));
    const hidden = sorted(windows.filter(isDimmed));
    const result = [];
    for (const m of monitorsFor(state, option, ninoScreen, true)) {
        if (scope === "tag") {
            const active = m.tags.filter(t => t.active).map(t => t.index);
            result.push(...sorted(windows.filter(w => w.monitor === m.name && onActiveTag(w, active))));
            continue;
        }
        result.push(...sorted(windows.filter(w => w.monitor === m.name && !isDimmed(w))));
        if (option !== "all") result.push(...hidden);
    }
    if (scope !== "tag" && option === "all") result.push(...hidden);
    return result;
}

// The dispatches (mmsg dispatch arguments) that focus a window: a hidden
// one is brought up on Nino's screen first — a scratchpad comes up on the
// focused monitor, the special tag must be shown there (lore.md L83).
// Nino's screen unknown: focus alone...
function focusSteps(w, ninoScreen) {
    const focus = `focusid client,${w.id}`;
    if (!isDimmed(w) || ninoScreen === "") return [focus];
    const steps = [`focusmon,${ninoScreen}`];
    if (!w.scratchpad) steps.push("toggle_special_tag");
    steps.push(focus);
    return steps;
}

// The tag-0 mark for a monitor: anything on tag 0 there, shown, urgent?
function tagZero(windows, monitorName) {
    const here = (windows || []).filter(w => w.monitor === monitorName && isTagZero(w));
    return { occupied: here.length > 0, active: here.some(w => w.visible), urgent: here.some(w => w.urgent) };
}

// Monitors with a tag-0 entry after their last tag (mango doesn't list
// tag 0; its windows say who's there). No windows → monitors unchanged...
function withTagZero(monitors, windows) {
    if (!windows) return monitors;
    return monitors.map(m => {
        const zero = tagZero(windows, m.name);
        const entry = { index: 0, active: zero.active, urgent: zero.urgent, clients: zero.occupied ? 1 : 0, layout: "" };
        // A new monitor object: the handed-in one stays as it was...
        return Object.assign({}, m, { tags: m.tags.concat([entry]) });
    });
}

// ---- Helpers ----

function monitorOf(m) {
    return { name: m.name, focused: m.active, layout: m.layout_symbol, tags: m.tags.map(tagOf) };
}

function windowOf(c) {
    return { id: c.id, app: c.appid || "", title: c.title || "", monitor: c.monitor, tags: c.tags.slice(),
        focused: c.is_focused === true, urgent: c.is_urgent === true, visible: c.is_visible === true, scratchpad: c.is_scratchpad === true };
}

function isTagZero(w) {
    return w.tags.indexOf(0) !== -1;
}

function onActiveTag(w, active) {
    if (w.scratchpad) return false;
    if (isTagZero(w)) return w.visible;
    return w.tags.some(t => active.indexOf(t) !== -1);
}

// One number per window for sorting: dimmed after the rest, then the
// lowest tag (tag 0 after 9, no tag last), then mango's own order...
function windowOrder(w, windows) {
    const tag = w.tags.length === 0 ? 99 : isTagZero(w) ? 10 : Math.min.apply(null, w.tags);
    return (isDimmed(w) ? 1e6 : 0) + tag * 1e3 + windows.indexOf(w);
}

function tagOf(t) {
    return { index: t.index, active: t.is_active, urgent: t.is_urgent, clients: t.client_count, layout: t.layout };
}

// ---- Self-check (run: node modules/mango/Mango.js) ----

// A real `mmsg get all-monitors` line, trimmed to two monitors...
const sample = '{"monitors":[{"name":"DP-1","active":true,"layout_symbol":"DW","tags":[{"index":1,"is_active":true,"is_urgent":false,"layout":"DW","client_count":2},{"index":2,"is_active":false,"is_urgent":false,"layout":"DW","client_count":0},{"index":3,"is_active":false,"is_urgent":false,"layout":"DW","client_count":0}],"active_client":{"id":4,"title":"Mango module","appid":"com.mitchellh.ghostty"}},{"name":"HDMI-A-1","active":false,"layout_symbol":"DW","tags":[{"index":1,"is_active":true,"is_urgent":false,"layout":"DW","client_count":0},{"index":2,"is_active":false,"is_urgent":false,"layout":"DW","client_count":0},{"index":3,"is_active":false,"is_urgent":false,"layout":"DW","client_count":0}],"active_client":{"id":2,"title":"x","appid":"y"}}]}';

function runSelfCheck() {
    // parse...
    const state = parse(sample);
    assertEqual([state.monitors[0].name, state.monitors[0].focused, state.monitors[0].layout], ["DP-1", true, "DW"], "parse monitor");
    assertEqual(state.monitors[0].tags[0], { index: 1, active: true, urgent: false, clients: 2, layout: "DW" }, "parse tag");
    assertEqual(parse("nope"), null, "not JSON");
    assertEqual(parse('{"x":1}'), null, "no monitors");
    assertEqual(parse('{"monitors":[{"name":"DP-1"}]}'), null, "monitor without tags");

    // sameState: a title change is no change, a tag switch is...
    const retitled = parse(sample.replace('"title":"Mango module"', '"title":"vim"'));
    assertEqual(sameState(state, retitled), true, "title ignored");
    const switched = parse(sample.replace('"index":1,"is_active":true', '"index":1,"is_active":false'));
    assertEqual(sameState(state, switched), false, "tag switch seen");
    assertEqual(sameState(null, state), false, "first state");

    // monitorsFor...
    Object.freeze(state.monitors);
    const names = list => list.map(m => m.name);
    assertEqual(names(monitorsFor(state, "nino", "HDMI-A-1", true)), ["HDMI-A-1"], "nino");
    assertEqual(names(monitorsFor(state, "focused", "HDMI-A-1", true)), ["DP-1"], "focused");
    assertEqual(names(monitorsFor(state, "all", "HDMI-A-1", true)), ["DP-1", "HDMI-A-1"], "all");
    assertEqual(names(monitorsFor(state, "all", "HDMI-A-1", false)), ["HDMI-A-1"], "all not allowed → nino");
    assertEqual(names(monitorsFor(state, "DP-1", "HDMI-A-1", true)), ["DP-1"], "by name");
    assertEqual(monitorsFor(state, "NOPE", "HDMI-A-1", true), [], "unknown name");
    assertEqual(monitorsFor(state, "nino", "", true), [], "nino screen unknown");
    assertEqual(monitorsFor(null, "nino", "DP-1", true), [], "no state");
    assertEqual(state.monitors.length, 2, "input untouched");

    // nextLayout...
    const layouts = [{ symbol: "T", name: "tile" }, { symbol: "S", name: "scroller" }, { symbol: "DW", name: "dwindle" }];
    assertEqual(nextLayout("DW", [], layouts), "tile", "empty cycle wraps over all");
    assertEqual(nextLayout("T", [], layouts), "scroller", "empty cycle steps");
    assertEqual(nextLayout("T", ["tile", "dwindle"], layouts), "dwindle", "cycle steps");
    assertEqual(nextLayout("S", ["tile", "dwindle"], layouts), "tile", "not in cycle → first");
    assertEqual(nextLayout("DW", [], []), "", "no layouts");
    assertEqual(nextLayout("T", ["nope", "dwindle"], layouts), "dwindle", "unknown names skipped");
    assertEqual(nextLayout("T", ["nope"], layouts), "", "only unknown names → nothing");
    assertEqual(unknownLayouts(["tile", "nope", "DW"], layouts), ["nope", "DW"], "unknown names (symbols aren't names)");
    assertEqual(unknownLayouts(["nope"], []), [], "layouts not read yet → none reported");

    // glyphFor...
    assertEqual(glyphFor("DW", layouts, { DW: "◆" }), "◆", "by symbol");
    assertEqual(glyphFor("DW", layouts, { dwindle: "◇" }), "◇", "by name");
    assertEqual(glyphFor("DW", layouts, {}), "DW", "fallback symbol");
    // tagItems: one item per tag, keyed "<monitor>:<index>"; the group
    // separator between monitors only...
    const sepRow = { separator: "row" };
    const tagged = tagItems(state.monitors, sepRow);
    assertEqual(tagged.map(t => t.key), ["DP-1:1", "DP-1:2", "DP-1:3", "sep:HDMI-A-1", "HDMI-A-1:1", "HDMI-A-1:2", "HDMI-A-1:3"], "tag keys, separator between");
    assertEqual(tagged[0].data, { monitor: "DP-1", tag: state.monitors[0].tags[0] }, "tag item data");
    assertEqual(tagged[3].separator, sepRow, "the separator handed in");
    assertEqual(tagItems([state.monitors[0]], sepRow).some(t => t.separator), false, "one monitor: no separator");
    assertEqual(tagItems([], sepRow), [], "no monitors: none");
    assertEqual([tagItems(state.monitors, false).some(t => t.separator), tagItems(state.monitors, false).length], [false, 6], "separator false: none");
    // ---- windows ----
    const client = (id, appid, title, monitor, tags, more) => Object.assign({ id: id, appid: appid, title: title, monitor: monitor, tags: tags,
        is_focused: false, is_urgent: false, is_visible: true, is_minimized: false, is_scratchpad: false, x: 0, y: 0 }, more || {});
    const clientsLine = JSON.stringify({ clients: [
        client(2, "vivaldi-stable", "Google Keep - Vivaldi", "HDMI-A-1", [0]),
        client(6, "org.gnome.Nautilus", "Music", "DP-1", [], { is_visible: false, is_minimized: true, is_scratchpad: true }),
        client(4, "com.mitchellh.ghostty", "btop", "DP-1", [1], { is_focused: true }),
        client(9, "com.mitchellh.ghostty", "~", "HDMI-A-1", [2], { is_visible: false }),
        client(1, "Hako", "", "DP-1", [1], { is_urgent: true }),
    ] });
    // parseWindows...
    const wins = parseWindows(clientsLine);
    assertEqual(wins[2], { id: 4, app: "com.mitchellh.ghostty", title: "btop", monitor: "DP-1", tags: [1], focused: true, urgent: false, visible: true, scratchpad: false }, "parse window");
    assertEqual(parseWindows("nope"), null, "windows: not JSON");
    assertEqual(parseWindows('{"monitors":[]}'), null, "windows: no clients");
    assertEqual(parseWindows('{"clients":[{"id":1}]}'), null, "windows: client without tags");
    // Titles count here (the list shows them)...
    assertEqual(sameState(wins, parseWindows(clientsLine.replace('"btop"', '"vim"'))), false, "retitle is a change");
    assertEqual(sameState(wins, parseWindows(clientsLine)), true, "same line, same windows");
    // isDimmed: hidden scratchpads and hidden tag-0 windows only...
    assertEqual(isDimmed(wins[1]), true, "hidden scratchpad dimmed");
    assertEqual(isDimmed(wins[0]), false, "shown tag 0 not dimmed");
    assertEqual(isDimmed(Object.assign({}, wins[0], { visible: false })), true, "hidden tag 0 dimmed");
    assertEqual(isDimmed(wins[3]), false, "window on a hidden tag not dimmed");
    // windowText...
    assertEqual(windowText(wins[2]), "btop", "title");
    assertEqual(windowText(wins[3]), "com.mitchellh.ghostty", "path title → app");
    assertEqual(windowText(wins[4]), "Hako", "empty title → app");
    assertEqual(windowText(Object.assign({}, wins[2], { title: "/home/x" })), "com.mitchellh.ghostty", "absolute path → app");
    // windowsFor: monitor order, then tag, then input order; dimmed last per monitor...
    Object.freeze(wins);
    const ids = list => list.map(w => w.id);
    assertEqual(ids(windowsFor(wins, state, "all", "HDMI-A-1", "monitor")), [4, 1, 9, 2, 6], "all monitors, hidden scratchpad once at the end");
    assertEqual(ids(windowsFor(wins, state, "DP-1", "HDMI-A-1", "tag")), [4, 1], "tag scope drops scratchpads");
    assertEqual(ids(windowsFor(wins, state, "nino", "HDMI-A-1", "monitor")), [9, 2, 6], "nino screen + the hidden scratchpad from DP-1");
    const hiddenZero = wins.map(w => w.id === 2 ? Object.assign({}, w, { visible: false }) : w);
    assertEqual(ids(windowsFor(hiddenZero, state, "DP-1", "HDMI-A-1", "monitor")), [4, 1, 2, 6], "DP-1 gets hidden tag 0 from HDMI-A-1 too (tag 0 before no tag)");
    assertEqual(ids(windowsFor(hiddenZero, state, "all", "HDMI-A-1", "monitor")), [4, 1, 9, 2, 6], "all: hidden ones once, tag 0 before no tag");
    const noneHidden = wins.filter(w => w.id !== 6);
    assertEqual(ids(windowsFor(noneHidden, state, "all", "HDMI-A-1", "monitor")), [4, 1, 9, 2], "all, nothing hidden: no last group");
    assertEqual(ids(windowsFor(wins, state, "nino", "HDMI-A-1", "tag")), [2], "tag scope: active tag 1 + shown tag 0");
    assertEqual(windowsFor(wins, null, "all", "DP-1", "monitor"), [], "no state");
    assertEqual(windowsFor(null, state, "all", "DP-1", "monitor"), [], "no windows");
    assertEqual(wins.length, 5, "windows untouched");
    // tagZero...
    assertEqual(tagZero(wins, "HDMI-A-1"), { occupied: true, active: true, urgent: false }, "tag 0 shown");
    assertEqual(tagZero(wins, "DP-1"), { occupied: false, active: false, urgent: false }, "no tag 0 here");
    assertEqual(tagZero(null, "DP-1"), { occupied: false, active: false, urgent: false }, "no windows yet");
    // withTagZero: a tag-0 entry after each monitor's last tag, new objects...
    const zeroed = withTagZero(state.monitors, wins);
    assertEqual(zeroed[1].tags.slice(-1)[0], { index: 0, active: true, urgent: false, clients: 1, layout: "" }, "tag 0 entry on HDMI-A-1");
    assertEqual(zeroed[0].tags.slice(-1)[0].clients, 0, "empty tag 0 on DP-1");
    assertEqual(zeroed[0].tags.length, 4, "after the 3 tags");
    assertEqual(state.monitors[0].tags.length, 3, "handed-in monitors untouched");
    assertEqual(withTagZero(state.monitors, null).length, 2, "no windows: monitors as they were");
    assertEqual(withTagZero(state.monitors, null)[0].tags.length, 3, "no windows: no tag 0");
    // focusSteps: hidden ones come up on Nino's screen...
    assertEqual(focusSteps(wins[1], "DVI-D-1"), ["focusmon,DVI-D-1", "focusid client,6"], "hidden scratchpad → Nino's screen");
    assertEqual(focusSteps(hiddenZero[0], "DVI-D-1"), ["focusmon,DVI-D-1", "toggle_special_tag", "focusid client,2"], "hidden tag 0 → special tag on Nino's screen");
    assertEqual(focusSteps(wins[2], "DVI-D-1"), ["focusid client,4"], "visible: focus only");
    assertEqual(focusSteps(wins[1], ""), ["focusid client,6"], "Nino's screen unknown: focus only");
    console.log("Mango self-check passed");
}

function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Mango self-check] ${label}: got ${a}, expected ${e}`);
}

// node only: every option a view or source reads (options.<name>) is
// declared in module.json — deleting one breaks the view silently...
function manifestCheck() {
    const fs = require("fs");
    const ConfigTools = require("../../lib/ConfigTools.js");
    const declared = Object.keys(ConfigTools.parseJson(fs.readFileSync(__dirname + "/module.json", "utf8")).options || {});
    for (const file of fs.readdirSync(__dirname).filter(f => f.endsWith(".qml"))) {
        const read = (fs.readFileSync(__dirname + "/" + file, "utf8").match(/options\.(\w+)/g) || []).map(m => m.slice(8));
        const missing = read.filter((name, i) => read.indexOf(name) === i && declared.indexOf(name) === -1);
        assertEqual(missing, [], `${file} reads options module.json doesn't declare`);
    }
    console.log("Mango manifest check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
    manifestCheck();
}
