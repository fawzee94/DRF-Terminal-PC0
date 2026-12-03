// Connection status as a glyph key. Pure functions, no QML.
// A status is { wired, wifiStrength, hasWifi, wifiEnabled, noInternet }:
// wifiStrength is 0–1 for the connected wifi network, null when none.

// Which glyph key a status shows: wired wins over wifi (NetworkManager
// routes through it first), then wifi by bars, then why we're offline...
function statusOf(status) {
    if (status.wired) return status.noInternet ? "wiredLimited" : "wired";
    if (status.wifiStrength !== null) return status.noInternet ? "wifiLimited" : "wifi" + barsFor(status.wifiStrength);
    // Wifi off only means something where there is wifi to turn off...
    if (status.hasWifi && !status.wifiEnabled) return "wifiOff";
    return "offline";
}

// The glyph for a status, from the user's glyph set...
function glyphFor(status, glyphs) {
    return glyphs[statusOf(status)];
}

// Signal strength 0–1 as 1–4 bars, a quarter each; a connected network
// always shows at least one bar...
function barsFor(strength) {
    return Math.min(4, Math.max(1, Math.ceil(strength * 4)));
}

// Guarded: `module` doesn't exist in QML's JS engine (lore.md L39)...
if (typeof module !== "undefined") {
    module.exports = { statusOf, glyphFor, barsFor };
}

// ---- Self-check (run: node modules/network/Network.js) ----

function runSelfCheck() {
    const base = { wired: false, wifiStrength: null, hasWifi: true, wifiEnabled: true, noInternet: false };
    const s = (changes) => statusOf(Object.assign({}, base, changes));
    // Wired, with and without internet; wired wins over a wifi network...
    assertEqual([s({ wired: true }), s({ wired: true, noInternet: true }), s({ wired: true, wifiStrength: 1 })],
        ["wired", "wiredLimited", "wired"], "wired");
    // Wifi bars by quarter, at least one; no internet is its own key...
    assertEqual([0, 0.25, 0.26, 0.5, 0.75, 0.76, 1].map(v => s({ wifiStrength: v })),
        ["wifi1", "wifi1", "wifi2", "wifi2", "wifi3", "wifi4", "wifi4"], "wifi bars");
    assertEqual(s({ wifiStrength: 0.9, noInternet: true }), "wifiLimited", "wifi limited");
    // Nothing connected: wifi off only where wifi hardware exists...
    assertEqual([s({ wifiEnabled: false }), s({}), s({ hasWifi: false, wifiEnabled: false })],
        ["wifiOff", "offline", "offline"], "offline reasons");
    // glyphFor picks from the glyph set...
    assertEqual(glyphFor(Object.assign({}, base, { wired: true }), { wired: "W" }), "W", "glyph lookup");
    console.log("Network self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Network self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
