// Volume as glyph, text and slider level. Pure functions, no QML.
// Volume is PipeWire's: 0 silent, 1 = 100 %, may go above.

// The glyph for a volume: mute when muted or silent, else by a third...
function glyphFor(volume, muted, glyphs) {
    if (muted || volume <= 0) return glyphs.mute;
    if (volume > 0.66) return glyphs.high;
    if (volume > 0.33) return glyphs.medium;
    return glyphs.low;
}

// The volume as "42%" — above 100 shown as it is ("150%")...
function percentText(volume) {
    return Math.round(volume * 100) + "%";
}

// The volume a press at `x` on a track `width` wide means, 0–1...
function levelAt(x, width) {
    if (width <= 0) return 0;
    return Math.max(0, Math.min(1, x / width));
}

// Guarded: `module` doesn't exist in QML's JS engine (lore.md L39)...
if (typeof module !== "undefined") {
    module.exports = { glyphFor, percentText, levelAt };
}

// ---- Self-check (run: node modules/audio/Audio.js) ----

function runSelfCheck() {
    const glyphs = { high: "H", medium: "M", low: "L", mute: "X" };
    // Each level band picks its glyph; muted or silent is the mute glyph...
    assertEqual([0, 0.2, 0.33, 0.34, 0.66, 0.67, 1, 1.5].map(v => glyphFor(v, false, glyphs)).join(""),
        "XLLMMHHH", "glyph per level");
    assertEqual(glyphFor(0.8, true, glyphs), "X", "muted wins");
    // Percent rounds, and shows above 100 as it is...
    assertEqual([percentText(0.42), percentText(0.005), percentText(1.5), percentText(0)], ["42%", "1%", "150%", "0%"], "percent text");
    // A press on the track: share of the width, clamped to the ends...
    assertEqual([levelAt(25, 100), levelAt(-5, 100), levelAt(130, 100), levelAt(10, 0)], [0.25, 0, 1, 0], "level at x");
    console.log("Audio self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Audio self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
