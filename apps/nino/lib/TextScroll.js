// Timing for text that scrolls when it doesn't fit its box. Pure functions.

// How long the glide to the text's end takes, in ms: the hidden part at
// `speed` text heights per second. 0 = doesn't scroll (fits, no speed, no height)...
function glideMs(textWidth, boxWidth, lineHeight, speed) {
    if (textWidth <= boxWidth || speed <= 0 || lineHeight <= 0) return 0;
    return Math.round((textWidth - boxWidth) / (speed * lineHeight) * 1000);
}

// ---- Self-check (run: node lib/TextScroll.js) ----

function runSelfCheck() {
    assertEqual(glideMs(100, 120, 10, 2), 0, "fits");
    assertEqual(glideMs(120, 120, 10, 2), 0, "exactly fits");
    assertEqual(glideMs(160, 120, 10, 2), 2000, "40 px over at 20 px/s");
    assertEqual(glideMs(160, 120, 10, 0), 0, "speed 0 never scrolls");
    assertEqual(glideMs(160, 120, 0, 2), 0, "no height");
    console.log("TextScroll self-check passed");
}

function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[TextScroll self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
