// Where the deck view's cards sit on the screen, and the state config the
// view draws them with. Pure functions.

// `count` cards of cardW × cardH in an areaW × areaH screen, `gap` px apart
// and from the edges: rows centred, the block centred. Cards past what
// fits are left out; at least one is always shown, even if it spills.
// { spots: [{x, y}] (one per shown card), shown, tooMany }...
function layout(count, cardW, cardH, areaW, areaH, gap) {
    const perRow = fitting(cardW, areaW, gap);
    const rows = Math.min(fitting(cardH, areaH, gap), Math.ceil(count / perRow));
    const shown = Math.min(count, perRow * rows);
    const spills = cardW + 2 * gap > areaW || cardH + 2 * gap > areaH;
    const top = (areaH - span(rows, cardH, gap)) / 2;
    const spots = [];
    for (let i = 0; i < shown; i++) {
        const row = Math.floor(i / perRow);
        // The last row may hold fewer cards — centred on its own width...
        const inRow = Math.min(perRow, shown - row * perRow);
        const left = (areaW - span(inRow, cardW, gap)) / 2;
        spots.push({ x: left + (i % perRow) * (cardW + gap), y: top + row * (cardH + gap) });
    }
    return { spots: spots, shown: shown, tooMany: shown < count || (count > 0 && spills) };
}

// A copy of a state's config that always splits into deck cards...
function asDeck(stateConfig) {
    return Object.assign({}, stateConfig, { overflow: "deck" });
}

// How many cards of `size` fit along `length` with `gap` between them and
// at both ends — never fewer than one...
function fitting(size, length, gap) {
    return Math.max(1, Math.floor((length - gap) / (size + gap)));
}

// The length of `n` cards of `size` with `gap` between them...
function span(n, size, gap) {
    return n > 0 ? n * size + (n - 1) * gap : 0;
}

// ---- Self-check (run: node nino/DeckSpread.js) ----
function runSelfCheck() {
    // One row, centred: 3 × 100 + 2 × 24 = 348 wide...
    assertEqual(layout(3, 100, 160, 1000, 600, 24),
        { spots: [{ x: 326, y: 220 }, { x: 450, y: 220 }, { x: 574, y: 220 }], shown: 3, tooMany: false }, "one row");
    // Three fit per row (352 px inside the margins): 3 + 2, each row centred,
    // the two-row block (344 high) centred too...
    assertEqual(layout(5, 100, 160, 400, 600, 24),
        { spots: [{ x: 26, y: 128 }, { x: 150, y: 128 }, { x: 274, y: 128 }, { x: 88, y: 312 }, { x: 212, y: 312 }], shown: 5, tooMany: false }, "wraps");
    // 3 per row × 2 rows fit, the rest are left out...
    const crowded = layout(20, 100, 160, 400, 400, 24);
    assertEqual([crowded.shown, crowded.tooMany, crowded.spots.length], [6, true, 6], "too many");
    // A card bigger than the screen is still shown, centred, spilling over...
    assertEqual(layout(1, 2000, 160, 1000, 600, 24), { spots: [{ x: -500, y: 220 }], shown: 1, tooMany: true }, "too big");
    assertEqual(layout(0, 100, 160, 1000, 600, 24), { spots: [], shown: 0, tooMany: false }, "no cards");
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
    module.exports = { layout, asDeck };
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
