// The lock program's setup, from the environment Nino starts it with.
// Pure functions — lock.qml reads the variables and hands them here.

// The NINO_LOCK_* variables → { screen, wallpapers, fade, graceMs,
// screensOffMs, testUnlockAfterMs }. Missing or bad values fall back, never throw:
// a lock must always come up...
function parseEnv(env) {
    return {
        screen: text(env.NINO_LOCK_SCREEN),
        wallpapers: wallpapersOf(env.NINO_LOCK_WALLPAPERS),
        fade: text(env.NINO_LOCK_FADE) !== "0",
        graceMs: secondsToMs(env.NINO_LOCK_GRACE),
        screensOffMs: secondsToMs(env.NINO_LOCK_SCREENS_OFF),
        testUnlockAfterMs: wholeNumber(env.NINO_LOCK_TEST_UNLOCK_AFTER)
    };
}

// The screen that gets the card: the wanted one if it's there, else the
// first (Nino's screen unplugged, or none named)...
function cardScreen(names, wanted) {
    if (names.indexOf(wanted) !== -1) return wanted;
    return names.length > 0 ? names[0] : "";
}

// A string, or "" for anything else (an unset variable)...
function text(value) {
    return typeof value === "string" ? value : "";
}

// JSON { "<screen>": "<file>" }; only string files kept...
function wallpapersOf(json) {
    let parsed;
    try {
        parsed = JSON.parse(text(json));
    } catch (e) {
        return {};
    }
    if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) return {};
    const result = {};
    for (const name of Object.keys(parsed))
        if (typeof parsed[name] === "string") result[name] = parsed[name];
    return result;
}

// Seconds (may be a fraction) → whole ms; junk or negative → 0...
function secondsToMs(value) {
    const n = Number(text(value));
    return text(value) !== "" && isFinite(n) && n > 0 ? Math.round(n * 1000) : 0;
}

// A whole, positive number; junk → 0...
function wholeNumber(value) {
    const n = Number(text(value));
    return text(value) !== "" && isFinite(n) && n > 0 ? Math.round(n) : 0;
}

function runSelfCheck() {
    assertEqual(parseEnv({ NINO_LOCK_SCREEN: "DP-1", NINO_LOCK_WALLPAPERS: '{"DP-1":"/a.png"}' }),
        { screen: "DP-1", wallpapers: { "DP-1": "/a.png" }, fade: true, graceMs: 0, screensOffMs: 0, testUnlockAfterMs: 0 }, "basic");
    assertEqual(parseEnv({ NINO_LOCK_WALLPAPERS: "{nope" }).wallpapers, {}, "bad JSON → {}");
    assertEqual(parseEnv({ NINO_LOCK_WALLPAPERS: '{"A":"/a","B":5}' }).wallpapers, { A: "/a" }, "non-string file dropped");
    assertEqual(parseEnv({}), { screen: "", wallpapers: {}, fade: true, graceMs: 0, screensOffMs: 0, testUnlockAfterMs: 0 }, "nothing set");
    assertEqual([parseEnv({ NINO_LOCK_SCREENS_OFF: "30" }).screensOffMs, parseEnv({ NINO_LOCK_SCREENS_OFF: "0" }).screensOffMs], [30000, 0], "screens off");
    assertEqual(parseEnv({ NINO_LOCK_FADE: "0" }).fade, false, "fade off");
    assertEqual([parseEnv({ NINO_LOCK_GRACE: "2" }).graceMs, parseEnv({ NINO_LOCK_GRACE: "x" }).graceMs,
        parseEnv({ NINO_LOCK_GRACE: "-1" }).graceMs, parseEnv({ NINO_LOCK_GRACE: "0.5" }).graceMs], [2000, 0, 0, 500], "grace");
    assertEqual(parseEnv({ NINO_LOCK_TEST_UNLOCK_AFTER: "60000" }).testUnlockAfterMs, 60000, "test escape");
    assertEqual([cardScreen(["A", "B"], "B"), cardScreen(["A", "B"], "gone"), cardScreen([], "A")], ["B", "A", ""], "card screen");
    console.log("Lock self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Lock self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
