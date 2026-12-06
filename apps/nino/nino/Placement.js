// Where Nino should be, from its three switches:
//   target  — anchor | free | cursor: what the spot is measured from
//   screen  — fixed | cursor: which monitor Nino lives on
//   contact — avoid | interact: keep clear of the mouse, or be reachable
// One pure function, three steps: pick the monitor, find the base spot on
// it, then dodge the cursor if avoiding. The screen and follow maths are
// handed in (`maths`), because a JS file importing another JS file breaks
// the node self-check (lore.md L39).

// Nino's spot: { x, y, screen }.
// state: { target, screen, contact, anchors, reanchored, home, homeScreen, fixedScreen, cursorDistance }
//   anchors: monitor name or "all" → anchor block; reanchored: monitor name → dropped spot
// world: { cursor (or null), centre (where Nino is heading), size, screens }
// maths: { ScreenSpace, FollowMath }
function spotFor(state, world, maths) {
    const monitor = monitorFor(state, world, maths);
    const base = baseSpot(state, world, monitor, maths);
    const spot = dodge(state, world, monitor, base, maths);
    return { x: spot.x, y: spot.y, screen: monitor };
}

// Step 1: fixed → the fixed monitor; cursor → the cursor's, if it has
// one (no reading yet, or a dead zone: the fixed monitor)...
function monitorFor(state, world, maths) {
    if (state.screen !== "cursor" || !world.cursor) return state.fixedScreen;
    return maths.ScreenSpace.screenAt(world.screens, world.cursor.x, world.cursor.y) || state.fixedScreen;
}

// Step 2: where Nino rests on that monitor...
function baseSpot(state, world, monitor, maths) {
    if (state.target === "anchor") return maths.ScreenSpace.anchorPoint(monitor, anchorFor(state.anchors, state.reanchored, monitor.name), world.size);
    if (state.target === "free") return maths.FollowMath.onScreen(freeSpot(state, monitor), world.size, monitor);
    // Cursor target: avoid is keepClear, interact is leash...
    if (!world.cursor) return maths.FollowMath.onScreen(world.centre, world.size, monitor);
    const settings = {
        style: state.contact === "avoid" ? "keepClear" : "leash",
        targetDistance: state.cursorDistance.targetDistance,
        bearing: state.cursorDistance.bearing,
        angle: state.cursorDistance.angle
    };
    return maths.FollowMath.followTarget(world.cursor, world.centre, world.size, monitor, settings);
}

// The anchor block for a monitor: its own block, else "all" — or, if
// that block re-anchors and a drop picked a spot on this monitor, that spot...
function anchorFor(anchors, reanchored, monitorName) {
    const own = anchors[monitorName] || anchors.all;
    const dropped = reanchored[monitorName];
    return own.drop === "reanchor" && dropped ? dropped : own;
}

// The home on this monitor: as is on its own monitor, the same
// proportion of the way across on another one. No home: the centre...
function freeSpot(state, monitor) {
    if (!state.home) return { x: monitor.x + monitor.width / 2, y: monitor.y + monitor.height / 2 };
    const from = state.homeScreen;
    if (!from || from === monitor) return state.home;
    return {
        x: monitor.x + (state.home.x - from.x) / from.width * monitor.width,
        y: monitor.y + (state.home.y - from.y) / from.height * monitor.height
    };
}

// Step 3: avoiding, with the cursor on this monitor and too close to the
// base spot → keepClear out of its way, straight away from it (bearing
// only shapes the cursor target). The cursor target dodged in step 2...
function dodge(state, world, monitor, base, maths) {
    if (state.contact !== "avoid" || state.target === "cursor" || !world.cursor) return base;
    if (maths.ScreenSpace.screenAt(world.screens, world.cursor.x, world.cursor.y) !== monitor) return base;
    const distance = state.cursorDistance.targetDistance;
    if (maths.FollowMath.gap(world.cursor, base, world.size) >= distance) return base;
    return maths.FollowMath.followTarget(world.cursor, world.centre, world.size, monitor,
        { style: "keepClear", targetDistance: distance, bearing: "free", angle: 0 });
}

// The switches after a summon (Nino called under the cursor): contact
// interact, anchor becomes free (free and cursor stay), a free Nino's home
// is the cursor, and a fixed Nino's monitor is the cursor's. New values;
// `state` is untouched...
function summoned(state, cursor, cursorScreen) {
    const target = state.target === "anchor" ? "free" : state.target;
    const free = target === "free";
    return {
        target: target,
        contact: "interact",
        home: free ? { x: cursor.x, y: cursor.y } : state.home,
        homeScreen: free ? cursorScreen : state.homeScreen,
        fixedScreen: state.screen === "fixed" ? cursorScreen : state.fixedScreen
    };
}

// The switches in force, per field: a field the state forces is this
// visit's change, else the forced value; any other is the shared value
// (a visit change left from another state never counts here).
// shared: { target, screen, contact }; forced, visit: only the fields they hold...
function switchesNow(shared, forced, visit) {
    const now = {};
    for (const field of Object.keys(shared))
        now[field] = !(field in forced) ? shared[field] : field in visit ? visit[field] : forced[field];
    return now;
}

// One switch set (IPC, summon): a field the state forces changes only for
// this visit, any other changes the shared value. New { shared, visit };
// the inputs are untouched...
function setSwitch(layers, forced, field, value) {
    const change = {};
    change[field] = value;
    if (field in forced) return { shared: layers.shared, visit: Object.assign({}, layers.visit, change) };
    return { shared: Object.assign({}, layers.shared, change), visit: layers.visit };
}

// Where a new context card goes (its centre): beside Nino, `gap` px
// apart — on the right if the card fits whole on the monitor there, else
// on the left — centred on Nino's height, then slid fully on screen.
// nino: { centre, size }; maths: { FollowMath }...
function besideSpot(nino, cardSize, monitor, gap, maths) {
    // Centre to centre: half of each, plus the gap...
    const apart = nino.size.width / 2 + gap + cardSize.width / 2;
    const rightEdge = nino.centre.x + apart + cardSize.width / 2;
    const fitsRight = rightEdge <= monitor.x + monitor.width;
    const x = fitsRight ? nino.centre.x + apart : nino.centre.x - apart;
    return maths.FollowMath.onScreen({ x: x, y: nino.centre.y }, cardSize, monitor);
}

// Where each card of a corner stack sits (popups): centres, in the order
// given (oldest first, nearest the corner), `margin` px from the corner's
// two edges of `monitor`, `gap` px apart, each further from the corner.
// `corner`: "topRight" | "topLeft" | "bottomRight" | "bottomLeft"...
function cornerStack(corner, margin, sizes, monitor, gap) {
    const right = corner.endsWith("Right");
    const top = corner.startsWith("top");
    const spots = [];
    // How far the stack reaches from the corner's edge so far...
    let reach = margin;
    for (const size of sizes) {
        const x = right ? monitor.x + monitor.width - margin - size.width / 2 : monitor.x + margin + size.width / 2;
        const y = top ? monitor.y + reach + size.height / 2 : monitor.y + monitor.height - reach - size.height / 2;
        spots.push({ x: x, y: y });
        reach += size.height + gap;
    }
    return spots;
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { spotFor, anchorFor, summoned, switchesNow, setSwitch, besideSpot, cornerStack };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
        throw new Error(`[Placement self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    const maths = { ScreenSpace: require("../lib/ScreenSpace.js"), FollowMath: require("../lib/FollowMath.js") };
    // The same uneven layout as ScreenSpace's self-check...
    const A = { name: "A", x: 0, y: 200, width: 1000, height: 800 };
    const B = { name: "B", x: 1000, y: 0, width: 1600, height: 900 };
    const C = { name: "C", x: 1000, y: 900, width: 1600, height: 900 };
    const screens = [A, B, C];
    const size = { width: 200, height: 100 };
    const cursorDistance = { targetDistance: 40, bearing: "free", angle: 135 };
    // A state with these switches, fixed on B, everything else plain...
    const state = (target, screen, contact, extra) => Object.assign({
        target: target, screen: screen, contact: contact,
        anchors: { all: { edge: "bottom", alignment: "center", margin: 20, drop: "snapBack" } }, reanchored: {},
        home: null, homeScreen: null, fixedScreen: B, cursorDistance: cursorDistance
    }, extra || {});
    const world = (cursor, centre) => ({ cursor: cursor, centre: centre || { x: 1800, y: 450 }, size: size, screens: screens });
    // Just x, y and the monitor's name, for comparing...
    const spot = (s, w) => { const r = spotFor(s, w, maths); return { x: r.x, y: r.y, screen: r.screen.name }; };

    assertEqual(spot(state("anchor", "fixed", "interact"), world({ x: 500, y: 600 })),
        { x: 1800, y: 830, screen: "B" }, "anchor, fixed: B's bottom centre");
    assertEqual(spot(state("anchor", "cursor", "interact"), world({ x: 500, y: 600 })),
        { x: 500, y: 930, screen: "A" }, "anchor, cursor's monitor: A's bottom centre");
    assertEqual(spot(state("free", "fixed", "interact", { home: { x: 1300, y: 400 }, homeScreen: B }), world({ x: 500, y: 600 })),
        { x: 1300, y: 400, screen: "B" }, "free, fixed: home");
    assertEqual(spot(state("free", "cursor", "interact", { home: { x: 1800, y: 450 }, homeScreen: B }), world({ x: 500, y: 600 })),
        { x: 500, y: 600, screen: "A" }, "free, cursor's monitor: same proportion on A");
    assertEqual(spot(state("free", "fixed", "interact"), world(null)),
        { x: 1800, y: 450, screen: "B" }, "free, no home yet: monitor centre");

    // Cursor target on a fixed monitor never leaves it...
    const kept = spot(state("cursor", "fixed", "interact"), world({ x: 900, y: 500 }, { x: 1200, y: 500 }));
    assertEqual(kept.screen === "B" && kept.x - 100 >= 1000, true, "cursor, fixed: stays whole on B");
    // Cursor target, avoid = keepClear on the cursor's monitor...
    const keepClear = maths.FollowMath.followTarget({ x: 1500, y: 400 }, { x: 1700, y: 400 }, size, B,
        { style: "keepClear", targetDistance: 40, bearing: "free", angle: 135 });
    assertEqual(spot(state("cursor", "cursor", "avoid"), world({ x: 1500, y: 400 }, { x: 1700, y: 400 })),
        { x: keepClear.x, y: keepClear.y, screen: "B" }, "cursor, avoid: keepClear");

    // Anchor per monitor: B's own block on B, "all" on A...
    const perMonitor = { anchors: { all: { edge: "bottom", alignment: "center", margin: 20, drop: "snapBack" },
                                    B: { edge: "top", alignment: "center", margin: 20, drop: "reanchor" } } };
    assertEqual(spot(state("anchor", "fixed", "interact", perMonitor), world(null)),
        { x: 1800, y: 70, screen: "B" }, "anchor per monitor: B's own block (top)");
    assertEqual(spot(state("anchor", "cursor", "interact", perMonitor), world({ x: 500, y: 600 })),
        { x: 500, y: 930, screen: "A" }, "anchor per monitor: A has none, uses all (bottom)");
    // A dropped spot counts only on its monitor, and only where that monitor re-anchors...
    const leftOfB = { edge: "left", alignment: "start", margin: 20, drop: "reanchor" };
    const withDrops = Object.assign({}, perMonitor, { reanchored: { B: leftOfB, A: leftOfB } });
    assertEqual(anchorFor(withDrops.anchors, withDrops.reanchored, "B"), leftOfB, "reanchor: B uses its dropped spot");
    assertEqual(anchorFor(withDrops.anchors, withDrops.reanchored, "A").edge, "bottom", "reanchor: A snaps back, its drop ignored");
    assertEqual(anchorFor(withDrops.anchors, {}, "C").edge, "bottom", "anchor: unknown monitor uses all");

    // Avoid around an anchor: near → out of the way, whole on B...
    const dodged = spotFor(state("anchor", "fixed", "avoid"), world({ x: 1800, y: 760 }, { x: 1800, y: 830 }), maths);
    assertEqual(maths.FollowMath.gap({ x: 1800, y: 760 }, dodged, size) >= 39.5, true, "avoid: dodged clear of the cursor");
    assertEqual(dodged.y + 50 <= 900 && dodged.x - 100 >= 1000 && dodged.x + 100 <= 2600, true, "avoid: dodge stays whole on B");
    // ...far, or on another monitor → the anchor itself...
    assertEqual(spot(state("anchor", "fixed", "avoid"), world({ x: 1800, y: 300 })),
        { x: 1800, y: 830, screen: "B" }, "avoid: cursor far, on the anchor");
    assertEqual(spot(state("anchor", "fixed", "avoid"), world({ x: 500, y: 600 })),
        { x: 1800, y: 830, screen: "B" }, "avoid: cursor on another monitor, on the anchor");
    // No cursor reading yet: the fixed monitor...
    assertEqual(spot(state("anchor", "cursor", "interact"), world(null)).screen, "B", "screen cursor, no reading: fixed monitor");

    // Summon: the switches after calling Nino under the cursor (on A)...
    const cursorA = { x: 500, y: 600 };
    const fromAnchor = state("anchor", "fixed", "avoid");
    const before = JSON.stringify(fromAnchor);
    const s1 = summoned(fromAnchor, cursorA, A);
    assertEqual([s1.target, s1.contact, s1.home, s1.homeScreen.name], ["free", "interact", cursorA, "A"], "summon: anchor → free, home at cursor");
    assertEqual(s1.fixedScreen.name, "A", "summon: fixed screen follows the cursor's monitor");
    assertEqual(JSON.stringify(fromAnchor), before, "summon: state untouched");
    const s2 = summoned(state("cursor", "cursor", "avoid"), cursorA, A);
    assertEqual([s2.target, s2.contact, s2.home, s2.fixedScreen.name], ["cursor", "interact", null, "B"], "summon: cursor target stays, cursor screen unchanged");
    const s3 = summoned(state("free", "cursor", "interact", { home: { x: 1300, y: 400 }, homeScreen: B }), cursorA, A);
    assertEqual([s3.target, s3.home, s3.homeScreen.name, s3.fixedScreen.name], ["free", cursorA, "A", "B"], "summon: free re-homed, cursor screen keeps fixed");
    // Switches per state: 1 and 2 use the shared target, 3 forces anchor.
    // Leaving a state empties the visit layer...
    const forced = { one: {}, two: {}, three: { target: "anchor" } };
    const target = (layers, name) => switchesNow(layers.shared, forced[name], layers.visit).target;
    let layers = { shared: { target: "cursor", screen: "fixed", contact: "interact" }, visit: {} };
    assertEqual(target(layers, "one"), "cursor", "switches: state 1 uses the shared target");
    layers = setSwitch(layers, forced.one, "target", "free");
    assertEqual(target(layers, "one"), "free", "switches: IPC in 1 changes the shared target");
    assertEqual(target(layers, "three"), "anchor", "switches: 3 forces anchor");
    assertEqual(target(layers, "two"), "free", "switches: back in 2, the shared target");
    // In 3, an IPC target lasts the visit; contact (not forced) is shared...
    const sharedBefore = JSON.stringify(layers.shared);
    const inThree = setSwitch(setSwitch(layers, forced.three, "target", "free"), forced.three, "contact", "avoid");
    assertEqual(target(inThree, "three"), "free", "switches: IPC in 3 holds for the visit");
    assertEqual(JSON.stringify(layers.shared), sharedBefore, "switches: inputs untouched");
    const left = { shared: inThree.shared, visit: {} };
    assertEqual(target(left, "three"), "anchor", "switches: back in 3, anchor again");
    assertEqual(switchesNow(left.shared, forced.one, {}), { target: "free", screen: "fixed", contact: "avoid" }, "switches: contact changed in 3 is shared");
    assertEqual(target(inThree, "one"), "free", "switches: a visit change from 3 doesn't leak into 1");

    // A new context card: beside Nino, right if it fits whole, else left;
    // centred on Nino's height, kept on screen...
    const card = { width: 120, height: 197 };
    const fm = { FollowMath: maths.FollowMath };
    assertEqual(besideSpot({ centre: { x: 1300, y: 400 }, size: size }, card, B, 8, fm), { x: 1468, y: 400 }, "card: right of Nino");
    assertEqual(besideSpot({ centre: { x: 2500, y: 400 }, size: size }, card, B, 8, fm), { x: 2332, y: 400 }, "card: no room right, left");
    assertEqual(besideSpot({ centre: { x: 1300, y: 40 }, size: size }, card, B, 8, fm), { x: 1468, y: 98.5 }, "card: kept on screen");
    // Corner stacks on B (x 1000–2600, y 0–900): oldest at the corner...
    const pop = { width: 220, height: 90 };
    assertEqual(cornerStack("topRight", 10, [pop, pop], B, 8), [{ x: 2480, y: 55 }, { x: 2480, y: 153 }], "top right, downwards");
    assertEqual(cornerStack("bottomLeft", 10, [pop, { width: 100, height: 50 }], B, 8), [{ x: 1120, y: 845 }, { x: 1060, y: 767 }], "bottom left, upwards, own sizes");
    assertEqual(cornerStack("topLeft", 0, [], B, 8), [], "empty stack");
    console.log("Placement self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
