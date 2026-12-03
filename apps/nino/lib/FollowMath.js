// Where a cursor-following item should go. Pure functions over plain
// points ({x, y}), sizes ({width, height}) and a screen rectangle
// ({x, y, width, height}). Reusable: no QML, no project config.
//
// Two styles:
//   leash     — a rope: inside targetDistance the cursor roams freely
//               (over the item too); beyond it, the item is pulled along.
//   keepClear — a rod: the gap is always exactly targetDistance, so the
//               cursor pushes the item ahead and drags it behind.
// Two bearings:
//   fixed — always at `angle` (compass degrees: 0 above, 90 right,
//           135 below-right, clockwise).
//   free  — along the line from the cursor to where the item is now.

// The item's new centre. Returns `centre` itself when it shouldn't move...
function followTarget(cursor, centre, size, screen, settings) {
    // Leash: still within reach — stay put...
    if (settings.style === "leash" && gap(cursor, centre, size) <= settings.targetDistance) return centre;
    const dir = direction(cursor, centre, settings);
    // Leash may overlap the cursor, so sliding it back on screen is enough...
    if (settings.style === "leash") return onScreen(place(cursor, dir, size, settings.targetDistance), size, screen);
    // keepClear: the nearest side to the wanted one where the box fits
    // whole. Sliding it back on screen instead would push it toward the
    // cursor, then away, every frame. No side fits (tiny screen): slide...
    return nearestFit(cursor, dir, size, screen, settings.targetDistance)
        || onScreen(place(cursor, dir, size, settings.targetDistance), size, screen);
}

// Turn away from `dir` in 1° steps, both ways, until the box placed on
// that side fits whole on the screen. Null if no side does...
function nearestFit(cursor, dir, size, screen, distance) {
    for (let turn = 0; turn <= 180; turn += 1) {
        for (const sign of [1, -1]) {
            const spot = place(cursor, rotate(dir, sign * turn), size, distance);
            if (fits(spot, size, screen)) return spot;
        }
    }
    return null;
}

// Which way from the cursor the item sits, as a unit vector...
function direction(cursor, centre, settings) {
    if (settings.bearing === "fixed") return compass(settings.angle);
    const dx = centre.x - cursor.x;
    const dy = centre.y - cursor.y;
    const length = Math.hypot(dx, dy);
    // Item centred exactly on the cursor: no line to follow, go below...
    if (length === 0) return { x: 0, y: 1 };
    return { x: dx / length, y: dy / length };
}

// Centre along `dir` from the cursor, at the closest spot where the gap
// between cursor and box is exactly `distance`...
function place(cursor, dir, size, distance) {
    const t = reach(Math.abs(dir.x), Math.abs(dir.y), size.width / 2, size.height / 2, distance);
    return { x: cursor.x + dir.x * t, y: cursor.y + dir.y * t };
}

// Shortest distance from a point to the box centred on `centre`; 0 inside...
function gap(point, centre, size) {
    const dx = Math.max(Math.abs(point.x - centre.x) - size.width / 2, 0);
    const dy = Math.max(Math.abs(point.y - centre.y) - size.height / 2, 0);
    return Math.hypot(dx, dy);
}

// How far along a direction (a, b = its x and y parts, both >= 0) the
// centre must go for the box (half sizes hw, hh) to be `distance` away.
// Three cases: the box's side faces the cursor (x part only), its top or
// bottom does (y part only), or its corner does (solve the circle)...
function reach(a, b, hw, hh, distance) {
    // Side facing: the y part never leaves the box's height...
    const sideOn = (hw + distance) / a;
    if (b * sideOn <= hh) return sideOn;
    // Top/bottom facing: the x part never leaves the box's width...
    const endOn = (hh + distance) / b;
    if (a * endOn <= hw) return endOn;
    // Corner facing: (a·t − hw)² + (b·t − hh)² = distance², larger root...
    const half = a * hw + b * hh;
    return half + Math.sqrt(half * half - (hw * hw + hh * hh - distance * distance));
}

// Compass degrees to a unit vector (screen y grows downward)...
function compass(angle) {
    // Wrap first, so 450 is exactly 90 rather than 90-plus-rounding...
    const radians = ((angle % 360) + 360) % 360 * Math.PI / 180;
    return { x: Math.sin(radians), y: -Math.cos(radians) };
}

// Turn a direction by `degrees` (clockwise on screen, y grows downward)...
function rotate(dir, degrees) {
    const r = degrees * Math.PI / 180;
    return { x: dir.x * Math.cos(r) - dir.y * Math.sin(r), y: dir.x * Math.sin(r) + dir.y * Math.cos(r) };
}

// Is the whole box on the screen? (A hair of slack for rounding)...
function fits(centre, size, screen) {
    const hw = size.width / 2 - 1e-6;
    const hh = size.height / 2 - 1e-6;
    return centre.x - hw >= screen.x && centre.x + hw <= screen.x + screen.width
        && centre.y - hh >= screen.y && centre.y + hh <= screen.y + screen.height;
}

// Slide the centre so the whole box fits on the screen...
function onScreen(centre, size, screen) {
    const hw = size.width / 2;
    const hh = size.height / 2;
    return {
        x: Math.min(Math.max(centre.x, screen.x + hw), screen.x + screen.width - hw),
        y: Math.min(Math.max(centre.y, screen.y + hh), screen.y + screen.height - hh)
    };
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { followTarget, gap, onScreen };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
        throw new Error(`[FollowMath self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    const screen = { x: 0, y: 0, width: 1000, height: 800 };
    const size = { width: 200, height: 100 };
    // Settings shorthand: style, bearing, angle; targetDistance is always 40...
    const s = (style, bearing, angle) => ({ style, targetDistance: 40, bearing, angle: angle || 0 });
    const go = (cursor, centre, settings) => followTarget(cursor, centre, size, screen, settings);

    assertEqual(gap({ x: 500, y: 300 }, { x: 500, y: 400 }, size), 50, "gap below");
    assertEqual(gap({ x: 500, y: 300 }, { x: 500, y: 390 }, size), 40, "gap below, at distance");
    assertEqual(gap({ x: 500, y: 300 }, { x: 500, y: 300 }, size), 0, "gap inside");

    assertEqual(go({ x: 500, y: 300 }, { x: 0, y: 0 }, s("keepClear", "fixed", 180)), { x: 500, y: 390 }, "fixed 180 (below)");
    assertEqual(go({ x: 500, y: 300 }, { x: 0, y: 0 }, s("keepClear", "fixed", 90)), { x: 640, y: 300 }, "fixed 90 (right)");
    assertEqual(go({ x: 500, y: 300 }, { x: 0, y: 0 }, s("keepClear", "fixed", 450)), { x: 640, y: 300 }, "angle wraps");

    assertEqual(go({ x: 500, y: 300 }, { x: 520, y: 330 }, s("leash", "free")), { x: 520, y: 330 }, "leash inside: no move");
    assertEqual(go({ x: 500, y: 300 }, { x: 500, y: 600 }, s("leash", "free")), { x: 500, y: 390 }, "leash pulls on rope");
    assertEqual(go({ x: 500, y: 370 }, { x: 500, y: 390 }, s("keepClear", "free")), { x: 500, y: 460 }, "keepClear pushes");

    // No room on the right: picks the nearest side that fits, whole and
    // exactly 40px clear...
    const squeezed = go({ x: 900, y: 300 }, { x: 0, y: 0 }, s("keepClear", "fixed", 90));
    assertEqual(Math.abs(gap({ x: 900, y: 300 }, squeezed, size) - 40) < 1e-6, true, "squeezed: 40px clear");
    assertEqual(squeezed.x + 100 <= 1000 + 1e-6 && squeezed.y + 50 <= 800, true, "squeezed: on screen");

    // Stable: with the cursor still, feeding the answer back in gives the
    // same answer — anything else flickers. Every cursor spot on a grid,
    // starting Nino on several sides of it, both styles...
    for (const style of ["keepClear", "leash"]) {
        for (let cx = 0; cx < 1000; cx += 13) {
            for (let cy = 0; cy < 800; cy += 11) {
                for (const [ox, oy] of [[150, 0], [-150, 0], [0, 80], [0, -80], [120, 70], [-120, -70]]) {
                    const c = { x: cx, y: cy };
                    const first = go(c, { x: cx + ox, y: cy + oy }, s(style, "free"));
                    const again = go(c, first, s(style, "free"));
                    if (Math.hypot(again.x - first.x, again.y - first.y) > 0.5) {
                        throw new Error(`[FollowMath self-check] ${style} flickers at cursor (${cx}, ${cy}): `
                            + `${JSON.stringify(first)} then ${JSON.stringify(again)}`);
                    }
                }
            }
        }
    }

    // Corner: whatever spot it picks must be clear of the cursor and on
    // screen (tiny tolerance: diagonal maths lands a hair under 40)...
    const cursor = { x: 990, y: 790 };
    const hop = go(cursor, { x: 0, y: 0 }, s("keepClear", "fixed", 135));
    assertEqual(gap(cursor, hop, size) >= 40 - 1e-9, true, "corner hop: clear of cursor");
    assertEqual(hop.x - 100 >= 0 && hop.x + 100 <= 1000 && hop.y - 50 >= 0 && hop.y + 50 <= 800,
        true, "corner hop: on screen");
    // onScreen, through the exports PositionState uses (screen 0,0 1000×800)...
    const fit = module.exports.onScreen;
    const scr = { x: 0, y: 0, width: 1000, height: 800 };
    assertEqual(fit({ x: 980, y: 400 }, { width: 200, height: 100 }, scr), { x: 900, y: 400 }, "half off the right slides in flush");
    assertEqual(fit({ x: 500, y: 400 }, { width: 200, height: 100 }, scr), { x: 500, y: 400 }, "inside stays put");
    assertEqual(fit({ x: 24, y: 24 }, { width: 320, height: 200 }, scr), { x: 160, y: 100 }, "corner pushes in on both axes");
    console.log("FollowMath self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
