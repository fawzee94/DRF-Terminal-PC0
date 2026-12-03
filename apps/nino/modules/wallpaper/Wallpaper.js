// Wallpaper: every decision the wallpaper service makes, as pure functions
// (same input → same output, nothing handed in is edited). Service.qml
// does the drawing, the timers and the saving.
//
// ScreenState = { folder, every, order: "ordered"|"random",
//                 fit: "crop"|"fit"|"stretch", file, history: [paths] }
// State       = { sync, paused, shared: ScreenState,
//                 screens: { <screen name>: ScreenState } }
// While synced, every screen shows `shared` — only `fit` stays its own.

// Still images by lowercase extension. No GIFs (author, 2026-11-30):
// ~1.5 cores on 3 screens (lore.md L87). No videos (author, 2026-12-02):
// Qt 6.12's FFmpeg playback leaks ~50 MB/hour (lore.md L88)...
const imageExtensions = ["png", "jpg", "jpeg", "webp", "bmp"];
// The fields a screen keeps, the allowed values of the choice ones, and
// how many earlier files "previous" can go back through...
const fields = ["folder", "every", "order", "fit", "file", "history"];
const choices = { order: ["ordered", "random"], fit: ["crop", "fit", "stretch"] };
const historyLength = 10;
// The intervals the card steps through ("off" = never cycle)...
const everyPresets = ["off", "30s", "1m", "5m", "15m", "30m", "1h", "2h"];

// True for a still image by its extension (not a GIF or a video)...
function isImage(path) {
    const dot = String(path).lastIndexOf(".");
    if (dot === -1) return false;
    return imageExtensions.indexOf(String(path).slice(dot + 1).toLowerCase()) !== -1;
}

// "30s", "15m", "2h" → milliseconds; anything else (0, off, typos) → 0,
// meaning never cycle...
function everyMs(text) {
    const match = /^(\d+)(s|m|h)$/.exec(String(text).trim());
    if (match === null) return 0;
    return Number(match[1]) * { s: 1000, m: 60000, h: 3600000 }[match[2]];
}

// A screen's first state, from the module's options...
function seed(options) {
    const o = options || {};
    return {
        folder: typeof o.folder === "string" ? o.folder : "",
        every: typeof o.every === "string" ? o.every : "15m",
        order: choices.order.indexOf(o.order) !== -1 ? o.order : "ordered",
        fit: choices.fit.indexOf(o.fit) !== -1 ? o.fit : "crop",
        file: "",
        history: []
    };
}

// The state at start: what was saved wins field by field; screens with
// nothing saved start from the options; saved screens not plugged in now
// are kept (the monitor may come back). Anything unreadable → seeded...
function restore(saved, options, names) {
    const good = saved !== null && typeof saved === "object";
    const savedScreens = good && saved.screens !== null && typeof saved.screens === "object" ? saved.screens : {};
    const screens = {};
    for (const name of Object.keys(savedScreens)) screens[name] = mergeScreen(seed(options), savedScreens[name]);
    for (const name of names) if (!screens.hasOwnProperty(name)) screens[name] = seed(options);
    return {
        sync: good && typeof saved.sync === "boolean" ? saved.sync : (options || {}).sync === true,
        paused: good && saved.paused === true,
        shared: mergeScreen(seed(options), good ? saved.shared : null),
        screens: screens
    };
}

// What a screen shows: the shared one while synced (with its own fit),
// else its own...
function shownFor(state, name) {
    const own = state.screens[name] || state.shared;
    if (!state.sync) return own;
    return Object.assign({}, state.shared, { fit: own.fit });
}

// The screen after one move. `files` = the folder's playable files,
// sorted; `how` = "next" (by the screen's order), "random" or
// "previous"; `random01` = a number in [0, 1) for random picks...
function step(s, files, how, random01) {
    if (how === "previous") return back(s, files);
    if (files.length === 0) return Object.assign({}, s, { file: "" });
    const random = how === "random" || s.order === "random";
    const file = random ? randomOther(s.file, files, random01) : nextAfter(s.file, files);
    return Object.assign({}, s, { file: file, history: remember(s.history, s.file, file) });
}

// A change to one screen's settings (any of the fields). While synced it
// goes to the shared one, except fit, which stays per screen...
function apply(state, name, changes) {
    const picked = pick(changes, fields);
    const fit = picked.hasOwnProperty("fit") ? { fit: picked.fit } : {};
    const rest = withoutKey(picked, "fit");
    const toShared = state.sync ? rest : {};
    const toScreen = state.sync ? fit : picked;
    const screens = Object.assign({}, state.screens);
    screens[name] = Object.assign({}, state.screens[name] || state.shared, toScreen);
    return Object.assign({}, state, { shared: Object.assign({}, state.shared, toShared), screens: screens });
}

// Sync on: every screen takes `fromName`'s settings and wallpaper. Sync
// off: each screen goes back to its own (kept untouched while synced)...
function setSync(state, on, fromName) {
    if (!on) return Object.assign({}, state, { sync: false });
    const from = state.screens[fromName] || state.shared;
    return Object.assign({}, state, { sync: true, shared: Object.assign({}, from) });
}

// The card's interval steps: one preset forward (1) or back (−1),
// wrapping. A custom value ("7m") goes to the nearest preset that way...
function stepEvery(text, direction) {
    const ms = everyMs(text);
    const times = everyPresets.map(everyMs);
    if (direction > 0) {
        const i = times.findIndex(t => t > ms);
        return everyPresets[i === -1 ? 0 : i];
    }
    const below = times.map((t, i) => t < ms ? i : -1).filter(i => i !== -1);
    return everyPresets[below.length === 0 ? everyPresets.length - 1 : below[below.length - 1]];
}

// The fit after this one, in turn...
function nextFit(fit) {
    const i = choices.fit.indexOf(fit);
    return choices.fit[(i + 1) % choices.fit.length];
}

// A folder dialog's URL ("file:///a%20b") as a plain path, no trailing "/"...
function pathOf(url) {
    const path = decodeURIComponent(String(url).replace(/^file:\/\//, ""));
    return path.length > 1 ? path.replace(/\/+$/, "") : path;
}

// The last part of a path...
function baseName(path) {
    const parts = String(path).split("/").filter(p => p !== "");
    return parts.length > 0 ? parts[parts.length - 1] : "";
}

// Back to the last file shown that still exists; deleted ones are dropped
// on the way. No history left → unchanged...
function back(s, files) {
    const history = s.history.slice();
    while (history.length > 0) {
        const file = history.pop();
        if (files.indexOf(file) !== -1) return Object.assign({}, s, { file: file, history: history });
    }
    return s;
}

// The file after `current` in the list, wrapping; first if it's gone...
function nextAfter(current, files) {
    const i = files.indexOf(current);
    return i === -1 ? files[0] : files[(i + 1) % files.length];
}

// Any file but `current` (the only file is allowed to repeat)...
function randomOther(current, files, random01) {
    const others = files.filter(f => f !== current);
    if (others.length === 0) return files[0];
    return others[Math.min(others.length - 1, Math.floor(random01 * others.length))];
}

// History with the file being left added — only a real change counts...
function remember(history, left, now) {
    if (left === "" || left === now) return history;
    return history.concat([left]).slice(-historyLength);
}

// A saved screen over a seed: each field kept only if it's the right kind...
function mergeScreen(base, saved) {
    if (saved === null || typeof saved !== "object") return base;
    const result = Object.assign({}, base);
    for (const key of ["folder", "every", "file"])
        if (typeof saved[key] === "string") result[key] = saved[key];
    for (const key of Object.keys(choices))
        if (choices[key].indexOf(saved[key]) !== -1) result[key] = saved[key];
    if (Array.isArray(saved.history)) result.history = saved.history.filter(f => typeof f === "string").slice(-historyLength);
    return result;
}

// A new object with only the listed keys...
function pick(object, keys) {
    const result = {};
    for (const key of keys) if (object.hasOwnProperty(key)) result[key] = object[key];
    return result;
}

// A new object without one key...
function withoutKey(object, key) {
    const result = Object.assign({}, object);
    delete result[key];
    return result;
}

function runSelfCheck() {
    // Intervals: s / m / h; anything else never cycles...
    assertEqual([everyMs("15m"), everyMs("30s"), everyMs("2h")], [900000, 30000, 7200000], "everyMs");
    assertEqual([everyMs("x"), everyMs("0"), everyMs("off"), everyMs(""), everyMs(undefined)], [0, 0, 0, 0, 0], "everyMs never");
    // Images by extension, any case; videos and GIFs skipped...
    assertEqual([isImage("/a/B.JPG"), isImage("a.mp4"), isImage("a.gif"), isImage("a.txt"), isImage("noext")],
        [true, false, false, false, false], "isImage");

    const options = { folder: "/wp", every: "15m", order: "ordered", fit: "crop", sync: false };
    const s = seed(options);
    assertEqual(s, { folder: "/wp", every: "15m", order: "ordered", fit: "crop", file: "", history: [] }, "seed");
    const at = (file, more) => Object.assign({}, s, { file: file }, more || {});
    const files = ["a", "b", "c"];

    // Next, ordered: wraps; a deleted current file → the first...
    const wrapped = step(at("c"), files, "next", 0);
    assertEqual([wrapped.file, wrapped.history], ["a", ["c"]], "next wraps");
    assertEqual(step(at("zz"), files, "next", 0).file, "a", "deleted current → first");
    assertEqual(step(at(""), files, "next", 0).history, [], "nothing shown before → no history");
    // Random: never the current one (unless it's the only one)...
    assertEqual(step(at("a", { order: "random" }), files, "next", 0).file, "b", "random next, 0");
    assertEqual(step(at("a", { order: "random" }), files, "next", 0.999).file, "c", "random next, ~1");
    assertEqual(step(at("a"), files, "random", 0).file, "b", "random regardless of order");
    assertEqual(step(at("a"), ["a"], "random", 0.5).file, "a", "one file → itself");
    assertEqual(step(at("a"), ["a"], "next", 0).history, [], "same file again → no history");
    // An empty folder: nothing shown...
    assertEqual(step(at("a"), [], "next", 0).file, "", "empty folder");
    // Previous goes back through what was shown, skipping deleted files...
    let walk = at("a");
    for (const how of ["next", "next"]) walk = step(walk, files, how, 0);
    assertEqual(walk.file, "c", "a → b → c");
    walk = step(walk, files, "previous", 0);
    assertEqual([walk.file, walk.history], ["b", ["a"]], "previous → b");
    walk = step(walk, files, "previous", 0);
    assertEqual([walk.file, walk.history], ["a", []], "previous → a");
    assertEqual(step(walk, files, "previous", 0), walk, "no history → unchanged");
    const skip = step(at("c", { history: ["a", "gone"] }), files, "previous", 0);
    assertEqual([skip.file, skip.history], ["a", []], "previous skips a deleted file");
    // History keeps the last 10...
    let long = at("a");
    for (let i = 0; i < 15; i++) long = step(long, files, "next", 0);
    assertEqual(long.history.length, 10, "history capped");

    // Restore: saved values win, a missing screen is seeded, an absent one kept...
    const saved = { sync: false, paused: true, shared: s,
        screens: { "DP-1": at("b", { folder: "/dp" }), "OLD-1": at("x") } };
    const back = restore(saved, options, ["DP-1", "HDMI-A-1"]);
    assertEqual([back.paused, back.screens["DP-1"].file, back.screens["DP-1"].folder], [true, "b", "/dp"], "restore keeps saved");
    assertEqual(back.screens["HDMI-A-1"], s, "restore seeds a new screen");
    assertEqual(back.screens["OLD-1"].file, "x", "restore keeps an absent screen");
    // A saved field of the wrong kind falls back to the seed...
    assertEqual(restore({ screens: { "DP-1": { folder: 3, fit: "zoom", file: "q" } } }, options, ["DP-1"]).screens["DP-1"],
        at("q"), "bad saved fields → seed");
    // Garbage → everything seeded, sync from options...
    for (const junk of [null, "x", 3, undefined]) {
        const fresh = restore(junk, Object.assign({}, options, { sync: true }), ["DP-1"]);
        assertEqual([fresh.sync, fresh.paused, fresh.screens["DP-1"], fresh.shared], [true, false, s, s], `restore ${junk}`);
    }

    // Sync on from DP-1: every screen shows DP-1's folder with its own fit...
    const two = restore({ screens: { "DP-1": at("a", { folder: "/dp" }), "HDMI-A-1": at("z", { folder: "/hd", fit: "fit" }) } },
        options, ["DP-1", "HDMI-A-1"]);
    const synced = setSync(two, true, "DP-1");
    assertEqual([shownFor(synced, "HDMI-A-1").folder, shownFor(synced, "HDMI-A-1").fit, shownFor(synced, "HDMI-A-1").file],
        ["/dp", "fit", "a"], "synced: shared folder, own fit");
    // A change while synced goes to the shared one; fit stays per screen...
    const changed = apply(apply(synced, "HDMI-A-1", { folder: "/x" }), "HDMI-A-1", { fit: "stretch" });
    assertEqual([shownFor(changed, "DP-1").folder, shownFor(changed, "DP-1").fit, shownFor(changed, "HDMI-A-1").fit],
        ["/x", "crop", "stretch"], "synced change shared, fit own");
    // Sync off: each screen back to its own earlier folder...
    const apart = setSync(changed, false, "DP-1");
    assertEqual([shownFor(apart, "DP-1").folder, shownFor(apart, "HDMI-A-1").folder, shownFor(apart, "HDMI-A-1").fit],
        ["/dp", "/hd", "stretch"], "sync off: own folders back");
    // Not synced: a change is that screen's alone; unknown keys are ignored...
    const own = apply(two, "DP-1", { every: "1m", bogus: 1 });
    assertEqual([own.screens["DP-1"].every, own.screens["HDMI-A-1"].every, "bogus" in own.screens["DP-1"]],
        ["1m", "15m", false], "own change");

    // Nothing handed in is ever edited...
    const before = JSON.stringify([two, synced, saved, files]);
    step(two.screens["DP-1"], files, "next", 0);
    apply(two, "DP-1", { folder: "/y" });
    apply(synced, "DP-1", { folder: "/y" });
    setSync(two, true, "DP-1");
    setSync(synced, false, "DP-1");
    restore(saved, options, ["DP-1", "NEW-1"]);
    assertEqual(JSON.stringify([two, synced, saved, files]), before, "inputs untouched");
    // The card's helpers: interval presets (a custom value steps to the
    // nearest preset that way), fit in turn, a dialog URL as a path, a short name...
    assertEqual([stepEvery("15m", 1), stepEvery("15m", -1), stepEvery("2h", 1), stepEvery("off", -1), stepEvery("0", 1)],
        ["30m", "5m", "off", "2h", "30s"], "stepEvery presets, wrapping");
    assertEqual([stepEvery("7m", 1), stepEvery("7m", -1), stepEvery("x", 1)], ["15m", "5m", "30s"], "stepEvery custom");
    assertEqual([nextFit("crop"), nextFit("fit"), nextFit("stretch"), nextFit("odd")], ["fit", "stretch", "crop", "crop"], "nextFit");
    assertEqual([pathOf("file:///home/f/My%20Walls"), pathOf("/plain/path/"), pathOf("")], ["/home/f/My Walls", "/plain/path", ""], "pathOf");
    assertEqual([baseName("/a/b/topo.mp4"), baseName("/a/b/"), baseName("")], ["topo.mp4", "b", ""], "baseName");
    console.log("Wallpaper self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Wallpaper self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
