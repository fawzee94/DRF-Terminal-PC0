// Screens and spots on them: which screen holds a global point, finding
// a screen by name, anchor spots (edge + alignment + margin) on a
// screen, and pushing at the edges between screens. Pure functions over
// plain screen rectangles (x, y, width, height, name — what Quickshell's
// ShellScreen carries, lore.md L22).
// Reusable: no QML, no project config.

// Every edge/alignment pair, the full list nearestAnchor() picks from...
const EDGES = ["top", "bottom", "left", "right"];
const ALIGNMENTS = ["start", "center", "end"];

// Which anchor spot on this screen is closest to a global point?
function nearestAnchor(screen, point, size, margin) {
    // Best match so far, and how far away it was...
    let best = null;
    let bestDistance = Infinity;
    // Try every edge with every alignment...
    for (const edge of EDGES) {
        for (const alignment of ALIGNMENTS) {
            // Where that spot would put the item's centre...
            const spot = anchorPoint(screen, { edge, alignment, margin }, size);
            // Squared distance is enough to compare, no square root needed...
            const distance = (spot.x - point.x) ** 2 + (spot.y - point.y) ** 2;
            // Closer than anything so far? Remember it...
            if (distance < bestDistance) {
                best = { edge, alignment };
                bestDistance = distance;
            }
        }
    }
    return best;
}

// Global centre point for an item of this size anchored on this screen...
function anchorPoint(screen, anchor, size) {
    // Top/bottom edges: alignment slides along x, the edge fixes y...
    if (anchor.edge === "top" || anchor.edge === "bottom") {
        return {
            x: slide(screen.x, screen.width, size.width, anchor.margin, anchor.alignment),
            y: anchor.edge === "top"
                ? screen.y + anchor.margin + size.height / 2
                : screen.y + screen.height - anchor.margin - size.height / 2
        };
    }
    // Left/right edges: alignment slides along y, the edge fixes x...
    return {
        x: anchor.edge === "left"
            ? screen.x + anchor.margin + size.width / 2
            : screen.x + screen.width - anchor.margin - size.width / 2,
        y: slide(screen.y, screen.height, size.height, anchor.margin, anchor.alignment)
    };
}

// The screen whose rectangle holds the global point, or null in a dead
// zone (a spot no monitor covers — real on uneven layouts, lore.md L25)...
function screenAt(screens, x, y) {
    // Look at each screen in turn...
    for (const s of screens) {
        // First one containing the point wins...
        if (contains(s, x, y)) return s;
    }
    return null;
}

// The screen with this name, or null if none has it...
function screenNamed(screens, name) {
    for (const s of screens) {
        if (s.name === name) return s;
    }
    return null;
}

// A remembered screen after the screens changed (a monitor unplugged, or
// all of them dropped and re-added around a suspend): itself while still
// listed, else the screen now carrying its name, else the first, else
// null. `name` is remembered separately — a gone screen reads as null...
function stillThere(screens, current, name) {
    if (current && screens.indexOf(current) !== -1) return current;
    return screenNamed(screens, name) || (screens.length > 0 ? screens[0] : null);
}

// How far a point is outside a screen, and past which side. Past two
// sides at once (a corner): the bigger overshoot wins. Inside: side ""...
function pushPast(screen, point) {
    const past = {
        left: screen.x - point.x,
        right: point.x - (screen.x + screen.width),
        top: screen.y - point.y,
        bottom: point.y - (screen.y + screen.height)
    };
    let best = { side: "", amount: 0 };
    for (const side of Object.keys(past)) {
        if (past[side] > best.amount) best = { side: side, amount: past[side] };
    }
    return best;
}

// Slide a box (centre + size) back flush against any edge of its screen
// it pokes past — but only where another screen lies beyond, overlapping
// the box. Outer edges (nothing beyond) are left alone, unless
// `everyEdge` (something is pushing out onto another screen: then the box
// stays whole, so it can't slide off an edge into nothing)...
function holdAtEdges(centre, size, screen, screens, everyEdge) {
    const hw = size.width / 2;
    const hh = size.height / 2;
    // The box's span along each axis, to test against neighbours...
    const spanX = [centre.x - hw, centre.x + hw];
    const spanY = [centre.y - hh, centre.y + hh];
    let { x, y } = centre;
    // An edge holds if it has a neighbour, or if every edge does...
    const holds = (side, span) => everyEdge || hasNeighbour(screen, side, span, screens);
    if (spanX[0] < screen.x && holds("left", spanY)) x = screen.x + hw;
    if (spanX[1] > screen.x + screen.width && holds("right", spanY)) x = screen.x + screen.width - hw;
    if (spanY[0] < screen.y && holds("top", spanX)) y = screen.y + hh;
    if (spanY[1] > screen.y + screen.height && holds("bottom", spanX)) y = screen.y + screen.height - hh;
    return { x, y };
}

// Where a box popping from `screen` onto `next` lands, pushed past
// `side`. A shared edge under the box: the matching spot on the far side
// of it. Only a corner between them: where it wants to be (`wanted`),
// kept whole on `next`...
function popSpot(screen, next, side, centre, wanted, size, screens) {
    const across = side === "left" || side === "right";
    const half = across ? size.height / 2 : size.width / 2;
    const along = across ? centre.y : centre.x;
    if (hasNeighbour(screen, side, [along - half, along + half], screens)) {
        const opposite = { left: "right", right: "left", top: "bottom", bottom: "top" }[side];
        return entrySpot(next, opposite, along, size);
    }
    return holdAtEdges(wanted, size, next, screens, true);
}

// Centre of a box just come in through `side` of a screen: flush against
// that edge, at `along` (y for left/right, x for top/bottom), kept whole...
function entrySpot(screen, side, along, size) {
    const hw = size.width / 2;
    const hh = size.height / 2;
    // Clamp a value so the box stays whole between low and high...
    const fit = (v, low, high, half) => Math.min(Math.max(v, low + half), high - half);
    if (side === "left") return { x: screen.x + hw, y: fit(along, screen.y, screen.y + screen.height, hh) };
    if (side === "right") return { x: screen.x + screen.width - hw, y: fit(along, screen.y, screen.y + screen.height, hh) };
    if (side === "top") return { x: fit(along, screen.x, screen.x + screen.width, hw), y: screen.y + hh };
    return { x: fit(along, screen.x, screen.x + screen.width, hw), y: screen.y + screen.height - hh };
}

// Does another screen touch this side of `screen`, overlapping `span`
// (the box's [low, high] along that edge)?
function hasNeighbour(screen, side, span, screens) {
    for (const s of screens) {
        if (s === screen) continue;
        // Touching that side exactly...
        const touches = side === "left" ? s.x + s.width === screen.x
            : side === "right" ? s.x === screen.x + screen.width
            : side === "top" ? s.y + s.height === screen.y
            : s.y === screen.y + screen.height;
        if (!touches) continue;
        // ...and running alongside the box somewhere...
        const low = side === "left" || side === "right" ? s.y : s.x;
        const high = low + (side === "left" || side === "right" ? s.height : s.width);
        if (low < span[1] && high > span[0]) return true;
    }
    return false;
}

// Centre position along one side: start hugs the low end, end the high
// end, center sits in the middle. Margin applies to start/end only...
function slide(start, length, size, margin, alignment) {
    if (alignment === "start") return start + margin + size / 2;
    if (alignment === "end") return start + length - margin - size / 2;
    return start + length / 2;
}

// Is the point inside this screen? Left/top edges count, right/bottom
// don't, so a point on a shared edge belongs to exactly one screen...
function contains(s, x, y) {
    return x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height;
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { nearestAnchor, anchorPoint, screenAt, screenNamed, stillThere, pushPast, holdAtEdges, entrySpot, popSpot };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
        throw new Error(`[ScreenSpace self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    // A made-up uneven layout with the real-world traps: a small screen A
    // offset down on the left, B and C stacked on the right, so two dead
    // zones sit above and below A...
    //
    //        B(1000,0 1600x900)
    //   A    ------------------
    //        C(1000,900 1600x900)
    const screens = [
        { name: "A", x: 0, y: 200, width: 1000, height: 800 },
        { name: "B", x: 1000, y: 0, width: 1600, height: 900 },
        { name: "C", x: 1000, y: 900, width: 1600, height: 900 },
    ];
    // Shorthand: the name of whatever screen is hit, or null...
    const at = (x, y) => (screenAt(screens, x, y) || { name: null }).name;
    assertEqual(at(500, 600), "A", "inside A");
    assertEqual(at(1800, 400), "B", "inside B");
    assertEqual(at(1800, 1300), "C", "inside C");
    assertEqual(at(500, 100), null, "dead zone above A");
    assertEqual(at(500, 1400), null, "dead zone below A");
    // Shared edges go to the right/lower screen...
    assertEqual(at(1000, 400), "B", "A|B edge");
    assertEqual(at(1800, 900), "C", "B/C edge");
    assertEqual(at(2600, 400), null, "past the right edge");

    assertEqual(screenNamed(screens, "C").y, 900, "screenNamed finds C");
    assertEqual(screenNamed(screens, "Z"), null, "screenNamed misses Z");

    // Anchor spots on B for a 200x100 item, 20px margin...
    const B = screens[1];
    const size = { width: 200, height: 100 };
    const spot = (edge, alignment) => anchorPoint(B, { edge, alignment, margin: 20 }, size);
    assertEqual(spot("bottom", "center"), { x: 1800, y: 830 }, "bottom center");
    assertEqual(spot("top", "start"), { x: 1120, y: 70 }, "top start");
    assertEqual(spot("right", "end"), { x: 2480, y: 830 }, "right end");
    assertEqual(spot("left", "center"), { x: 1120, y: 450 }, "left center");
    // Nearest spot to a drop...
    assertEqual(nearestAnchor(B, { x: 1700, y: 150 }, size, 20),
        { edge: "top", alignment: "center" }, "nearest: top middle");
    assertEqual(nearestAnchor(B, { x: 2500, y: 500 }, size, 20),
        { edge: "right", alignment: "center" }, "nearest: right middle");
    const n = nearestAnchor(B, { x: 1050, y: 880 }, size, 20);
    assertEqual(anchorPoint(B, { edge: n.edge, alignment: n.alignment, margin: 20 }, size),
        { x: 1120, y: 830 }, "nearest: bottom-left corner");

    // How far a pointer is past a screen's edge...
    const A = screens[0], C = screens[2];
    assertEqual(pushPast(A, { x: 1040, y: 500 }), { side: "right", amount: 40 }, "push: 40 past A's right");
    assertEqual(pushPast(A, { x: 500, y: 500 }), { side: "", amount: 0 }, "push: inside A");
    assertEqual(pushPast(B, { x: 2650, y: -10 }), { side: "right", amount: 50 }, "push: corner, larger side wins");
    // Held flush only against edges with a monitor beyond...
    assertEqual(holdAtEdges({ x: 950, y: 500 }, size, A, screens), { x: 900, y: 500 }, "hold: B beyond A");
    assertEqual(holdAtEdges({ x: 50, y: 500 }, size, A, screens), { x: 50, y: 500 }, "hold: outer left untouched");
    assertEqual(holdAtEdges({ x: 2550, y: 400 }, size, B, screens), { x: 2550, y: 400 }, "hold: outer right untouched");
    assertEqual(holdAtEdges({ x: 1800, y: 880 }, size, B, screens), { x: 1800, y: 850 }, "hold: C below B");
    // Pushing out onto another screen: every edge holds, outer ones too...
    assertEqual(holdAtEdges({ x: 950, y: 990 }, size, A, screens, true), { x: 900, y: 950 }, "hold: every edge while pushing");
    // Where Nino comes out on the new screen...
    assertEqual(entrySpot(B, "left", 500, size), { x: 1100, y: 500 }, "entry: B's left");
    assertEqual(entrySpot(B, "left", 880, size), { x: 1100, y: 850 }, "entry: clamped along the edge");
    assertEqual(entrySpot(C, "top", 1800, size), { x: 1800, y: 950 }, "entry: C's top");
    // Where a pop lands: a shared edge → the matching spot on it...
    assertEqual(popSpot(A, B, "right", { x: 900, y: 500 }, { x: 1500, y: 300 }, size, screens),
        { x: 1100, y: 500 }, "pop: shared edge, matching spot");
    // ...a corner (no shared edge under the box) → where it wants to be, kept whole.
    // A's bottom has nothing under it; C is only diagonally across...
    assertEqual(popSpot(A, C, "bottom", { x: 900, y: 950 }, { x: 1300, y: 920 }, size, screens),
        { x: 1300, y: 950 }, "pop: corner, wanted spot fitted on C");
    // A remembered screen after the screens changed: kept while listed;
    // gone (null, or an old object) → the new one with its name, else the
    // first, else null (no screens at all)...
    const P = { name: "P" }, Q = { name: "Q" }, newP = { name: "P" };
    assertEqual([stillThere([P, Q], P, "P"), stillThere([newP, Q], null, "P"), stillThere([newP, Q], P, "P"),
        stillThere([Q], null, "P"), stillThere([], null, "P")].map(x => x === null ? null : x === newP ? "newP" : x.name),
        ["P", "newP", "newP", "Q", null], "still there");
    console.log("ScreenSpace self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
