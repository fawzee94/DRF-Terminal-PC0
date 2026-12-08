// The state config the deck view and the flock draw their cards with.
// Pure functions. (Where deck view cards sit: Formation.js.)

// A copy of a state's config that always splits into deck cards...
function asDeck(stateConfig) {
    return Object.assign({}, stateConfig, { overflow: "deck" });
}

// ---- Self-check (run: node nino/DeckSpread.js) ----
function runSelfCheck() {
    // The config is copied with overflow deck, the original untouched...
    const state = { overflow: "scroll", width: 1 };
    assertEqual(asDeck(state), { overflow: "deck", width: 1 }, "asDeck");
    assertEqual(state, { overflow: "scroll", width: 1 }, "asDeck leaves the original alone");
    console.log("DeckSpread self-check passed");
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[DeckSpread self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Guarded the way lore.md L39 asks: `module` doesn't exist in QML's JS engine...
if (typeof module !== "undefined") {
    module.exports = { asDeck };
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
