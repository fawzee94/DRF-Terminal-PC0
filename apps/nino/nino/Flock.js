// The flock's motion: one step of boids for a state's pages around their
// leader (Nino). Pure — same input, same output, nothing outside touched.
// Reynolds' steering, adapted to boxes:
//   arrive   — a light spring pulls each page to the leader, aiming behind
//              it while it moves (a trail), damped so it settles
//   separate — boxes are pushed apart (each other and the leader) until
//              `gap` px lie between them: moved, not steered, so they
//              never overlap
//   walls    — a page stays whole on the leader's monitor
//   flee     — with a cursor handed in (contact avoid), pages near it are
//              pushed away
// Settled (every page still, nothing pushing): the caller stops ticking
// until something changes (no CPU at rest).

// Spring strength (per s²) and damping (per s): a light overshoot, then
// rest — about 0.6 of critical damping. Softer (author, 2026-12-06: 144
// felt snappy)...
const SPRING = 49;
const DAMPING = 8.4;
// How fast a page may be pushed aside (px/s): overlaps slide apart over a
// few frames instead of jumping (author: "enforced too hardly")...
const PUSH_SPEED = 400;
// A folding page this close to the leader (px) tucks in...
const TUCK_DISTANCE = 6;
// How hard a hovered flock brakes (per s): stopped in about half a second...
const BRAKE = 8;
// The comfort zone's slack over a tight fit of every box...
const COMFORT_SLACK = 1.3;
// How far ahead in time the trail looks (s), and the longest step taken
// (a stalled frame shouldn't fling pages)...
const TRAIL_TIME = 0.15;
const MAX_DT = 1 / 30;
// Below this speed (px/s) a page counts as still...
const STILL = 4;
// How many times per step overlapping boxes are pushed apart...
const PASSES = 12;

// One step. pages: [{ x, y, vx, vy, pinned }] (centres and px/s; a pinned
// page — held by a drag — doesn't move but still pushes the others).
// leader: { x, y, vx, vy }. world: { size: { width, height } (every box),
// area: { x, y, width, height } (the monitor), cursor: { x, y } or null }.
// settings: { gap, speed, fleeDistance, frozen, folded } — frozen (the
// flock is hovered): no pull, pages ease to a stop where they are; folded:
// every page flies into the leader and rides there tucked (pages: also
// `tucked`, and `reveal` 0..1: how much of it shows — it only grows
// coming out of the leader and only shrinks folding in, so a page merely
// passing near the leader keeps its size). Unfolded again, tucked pages start on the leader and the
// separation bursts them out. dt: seconds.
// Returns { pages: new list, settled }...
function step(pages, leader, world, settings, dt) {
    const t = Math.min(dt, MAX_DT);
    if (settings.folded) return folding(pages, leader, world, settings, t);
    pages = pages.map(p => p.tucked ? Object.assign({}, p, { tucked: false, x: leader.x, y: leader.y, reveal: 0 }) : p);
    const goal = trailPoint(leader, world.size);
    const comfort = comfortRadius(pages.length, world.size, settings.gap);
    // Steer: spring to the goal, damping, flee, then the speed cap...
    let next = pages.map(p => p.pinned ? Object.assign({}, p, { vx: 0, vy: 0 })
        : settings.frozen ? braked(p, t) : steered(p, goal, comfort, world, settings, t));
    // Move, then push apart and keep on the monitor (positions only)...
    next = next.map(p => p.pinned ? p : Object.assign({}, p, { x: p.x + p.vx * t, y: p.y + p.vy * t }));
    next = eased(next, separated(next, leader, world.size, world.area, settings.gap), PUSH_SPEED * t, world);
    // The real velocity is how far it went: a page held back by a
    // neighbour or a wall isn't moving, so it can settle...
    next = next.map((p, i) => p.pinned ? p : Object.assign({}, p, {
        vx: (p.x - pages[i].x) / t, vy: (p.y - pages[i].y) / t
    }));
    next = next.map(p => Object.assign({}, p, { reveal: Math.max(p.reveal || 0, outOf(p, leader, world.size)) }));
    const settled = isStill(next, leader) && !fleeing(next, world, settings) && !crowded(next, leader, world.size, settings.gap);
    if (settled) next = next.map(p => Object.assign({}, p, { vx: 0, vy: 0 }));
    return { pages: next, settled: settled };
}

// Where the pages aim: the leader, or behind it while it moves (the way
// it came), at most a box away...
function trailPoint(leader, size) {
    const speed = Math.hypot(leader.vx, leader.vy);
    if (speed < STILL) return { x: leader.x, y: leader.y };
    const back = Math.min(speed * TRAIL_TIME, Math.max(size.width, size.height));
    return { x: leader.x - leader.vx / speed * back, y: leader.y - leader.vy / speed * back };
}

// The comfort zone round the goal: a circle that holds every box and the
// leader's with their gaps (times a little slack). Inside it a page feels
// no pull and stops wherever it's clear, so there are no set spots to
// fight over...
function comfortRadius(count, size, gap) {
    const area = (count + 1) * (size.width + gap) * (size.height + gap);
    return Math.sqrt(area / Math.PI) * COMFORT_SLACK;
}

// A hovered flock: no pull, the velocity eased away...
function braked(p, t) {
    const keep = Math.exp(-BRAKE * t);
    return Object.assign({}, p, { vx: p.vx * keep, vy: p.vy * keep });
}

// A page's new velocity: spring back only from outside the comfort zone,
// damped, fleeing the cursor, capped at `speed`...
function steered(p, goal, comfort, world, settings, t) {
    const dx = goal.x - p.x;
    const dy = goal.y - p.y;
    const distance = Math.hypot(dx, dy);
    const pull = distance > comfort ? SPRING * (distance - comfort) / distance : 0;
    let ax = pull * dx - DAMPING * p.vx;
    let ay = pull * dy - DAMPING * p.vy;
    const away = fleeFrom(p, world, settings);
    ax += away.x;
    ay += away.y;
    return Object.assign({}, p, capped(p.vx + ax * t, p.vy + ay * t, settings.speed));
}

// The push away from the cursor: none unless it's within fleeDistance of
// the box, then stronger the closer it gets...
function fleeFrom(p, world, settings) {
    const c = world.cursor;
    if (!c) return { x: 0, y: 0 };
    const reach = settings.fleeDistance - boxGap(p, c, world.size);
    if (reach <= 0) return { x: 0, y: 0 };
    const dx = p.x - c.x;
    const dy = p.y - c.y;
    const length = Math.hypot(dx, dy) || 1;
    // Strong enough to beat the spring at a box's distance...
    const strength = SPRING * 4 * reach;
    return { x: dx / length * strength, y: dy / length * strength };
}

// Is the cursor close enough to some page to make it flee? (So the caller
// wakes the flock only for a cursor that matters.)...
function nearAny(pages, cursor, size, fleeDistance) {
    return pages.some(p => !p.pinned && boxGap(p, cursor, size) < fleeDistance);
}

// Is any page still within the cursor's flee distance?
function fleeing(pages, world, settings) {
    const c = world.cursor;
    return c !== null && c !== undefined && pages.some(p => !p.pinned && boxGap(p, c, world.size) < settings.fleeDistance);
}

// Px from a point to a box (0 inside it)...
function boxGap(p, point, size) {
    const dx = Math.max(0, Math.abs(point.x - p.x) - size.width / 2);
    const dy = Math.max(0, Math.abs(point.y - p.y) - size.height / 2);
    return Math.hypot(dx, dy);
}

// A velocity no faster than max...
function capped(vx, vy, max) {
    const speed = Math.hypot(vx, vy);
    if (speed <= max) return { vx: vx, vy: vy };
    return { vx: vx / speed * max, vy: vy / speed * max };
}

// Folding: each page springs straight to the leader (no comfort zone, no
// separation) and, once there, is tucked — kept on the leader from then
// on. Settled when every page is tucked...
function folding(pages, leader, world, settings, t) {
    const next = pages.map(p => {
        if (p.pinned) return p;
        if (p.tucked) return Object.assign({}, p, { x: leader.x, y: leader.y, vx: 0, vy: 0 });
        const v = capped(p.vx + (SPRING * (leader.x - p.x) - DAMPING * p.vx) * t,
                         p.vy + (SPRING * (leader.y - p.y) - DAMPING * p.vy) * t, settings.speed);
        const moved = kept({ x: p.x + v.vx * t, y: p.y + v.vy * t }, world.size, world.area);
        const home = Math.hypot(leader.x - moved.x, leader.y - moved.y) < TUCK_DISTANCE;
        if (home) return Object.assign({}, p, { x: leader.x, y: leader.y, vx: 0, vy: 0, tucked: true, reveal: 0 });
        const reveal = Math.min(p.reveal === undefined ? 1 : p.reveal, outOf(moved, leader, world.size));
        return Object.assign({}, p, moved, { vx: (moved.x - p.x) / t, vy: (moved.y - p.y) / t, reveal: reveal });
    });
    return { pages: next, settled: next.every(p => p.pinned || p.tucked) };
}

// How far out of the leader a page is: 0 on it, 1 a box away or more...
function outOf(p, leader, size) {
    return Math.min(1, Math.hypot(p.x - leader.x, p.y - leader.y) / Math.max(size.width, size.height));
}

// Each page moved toward its pushed-apart spot by at most `limit` px,
// still kept whole on the monitor...
function eased(before, after, limit, world) {
    return after.map((p, i) => {
        const dx = p.x - before[i].x;
        const dy = p.y - before[i].y;
        const length = Math.hypot(dx, dy);
        if (p.pinned || length <= limit) return p;
        const moved = { x: before[i].x + dx / length * limit, y: before[i].y + dy / length * limit };
        return Object.assign({}, p, kept(moved, world.size, world.area));
    });
}

// Pages pushed apart from each other and from the leader until `gap` px
// lie between every two boxes, and kept whole on the monitor — the walls
// in every pass, so a page pressed into a corner passes the push on to
// its neighbours instead of fighting the wall. The leader and pinned
// pages don't give way; two free pages share the push...
function separated(pages, leader, size, area, gap) {
    const moved = pages.map(p => Object.assign({}, p));
    for (let pass = 0; pass < PASSES; pass++) {
        // Out of the leader first, each at its own angle if on its spot —
        // so a heap starts spreading every way at once...
        for (let i = 0; i < moved.length; i++) if (!moved[i].pinned) pushOut(moved[i], leader, size, area, gap, i);
        for (let i = 0; i < moved.length; i++)
            for (let j = i + 1; j < moved.length; j++) pushPair(moved[i], moved[j], size, gap, i * moved.length + j);
        for (const page of moved) if (!page.pinned) Object.assign(page, kept(page, size, area));
    }
    return moved;
}

// Two pages apart: each takes half, or all of it if the other is pinned.
// (Works on the copies `separated` made.)...
function pushPair(a, b, size, gap, i) {
    if (a.pinned && b.pinned) return;
    const push = overlap(a, b, size, gap, i);
    if (push === null) return;
    const shareA = a.pinned ? 0 : b.pinned ? 1 : 0.5;
    a.x -= push.x * shareA;
    a.y -= push.y * shareA;
    b.x += push.x * (1 - shareA);
    b.y += push.y * (1 - shareA);
}

// A page out of a box that doesn't move (the leader): away from its
// centre — or, where that would leave the monitor, the shortest straight
// way out a side that doesn't. Only away from the centre, a page between
// the leader and a corner was pushed into the walls for good...
function pushOut(page, fixed, size, area, gap, i) {
    const push = overlap(fixed, page, size, gap, i);
    if (push === null) return;
    // Away from the centre whenever that stays on the monitor (side
    // exits everywhere made pages flip between them and never settle)...
    if (onMonitor({ x: page.x + push.x, y: page.y + push.y }, size, area)) {
        page.x += push.x;
        page.y += push.y;
        return;
    }
    const ox = size.width + gap;
    const oy = size.height + gap;
    const ways = [push,
        { x: fixed.x + ox - page.x, y: 0 }, { x: fixed.x - ox - page.x, y: 0 },
        { x: 0, y: fixed.y + oy - page.y }, { x: 0, y: fixed.y - oy - page.y }];
    const fits = ways.filter(w => onMonitor({ x: page.x + w.x, y: page.y + w.y }, size, area));
    const best = (fits.length > 0 ? fits : [push]).reduce((a, b) => Math.hypot(b.x, b.y) < Math.hypot(a.x, a.y) ? b : a);
    page.x += best.x;
    page.y += best.y;
}

// Is the box whole on the monitor (half a px allowed)?
function onMonitor(p, size, area) {
    const k = kept(p, size, area);
    return Math.abs(k.x - p.x) < 0.5 && Math.abs(k.y - p.y) < 0.5;
}

// How far b must move (from a) so `gap` px lie between them, or null if
// they're apart already. Along the line between the centres (out through
// the nearer side), so a heap spreads every way, not into a row. Boxes on
// the same spot part at an angle picked by `i`...
function overlap(a, b, size, gap, i) {
    let dx = b.x - a.x;
    let dy = b.y - a.y;
    if (dx === 0 && dy === 0) {
        const angle = i * 2.399963; // the golden angle: even spread
        dx = Math.cos(angle) * 0.001;
        dy = Math.sin(angle) * 0.001;
    }
    const ox = size.width + gap - Math.abs(dx);
    const oy = size.height + gap - Math.abs(dy);
    if (ox <= 0 || oy <= 0) return null;
    // Along the centre line: how far until each side is clear, the nearer wins...
    const length = Math.hypot(dx, dy);
    const ux = dx / length;
    const uy = dy / length;
    const tx = ux !== 0 ? ox / Math.abs(ux) : Infinity;
    const ty = uy !== 0 ? oy / Math.abs(uy) : Infinity;
    const t = Math.min(tx, ty);
    return { x: ux * t, y: uy * t };
}

// Do any two boxes (pages and the leader) still sit closer than the gap
// (half a px allowed)?
function crowded(pages, leader, size, gap) {
    const all = pages.concat([leader]);
    for (let i = 0; i < all.length; i++)
        for (let j = i + 1; j < all.length; j++)
            if (overlap(all[i], all[j], size, gap - 0.5, i) !== null) return true;
    return false;
}

// A centre that keeps the box whole inside the area...
function kept(p, size, area) {
    return {
        x: clamp(p.x, area.x + size.width / 2, area.x + area.width - size.width / 2),
        y: clamp(p.y, area.y + size.height / 2, area.y + area.height - size.height / 2)
    };
}

function clamp(v, low, high) {
    return Math.max(low, Math.min(high, v));
}

// Every free page and the leader below the still speed...
function isStill(pages, leader) {
    if (Math.hypot(leader.vx, leader.vy) >= STILL) return false;
    return pages.every(p => p.pinned || Math.hypot(p.vx, p.vy) < STILL);
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { step, nearAny };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Flock self-check] ${label}: got ${a}, expected ${e}`);
}

function runSelfCheck() {
    const size = { width: 40, height: 60 };
    const area = { x: 0, y: 0, width: 1600, height: 900 };
    const settings = { gap: 12, speed: 1500, fleeDistance: 40 };
    const still = (x, y) => ({ x: x, y: y, vx: 0, vy: 0 });
    const world = (cursor) => ({ size: size, area: area, cursor: cursor || null });
    // Run steps at 60 fps until settled (or the limit); { pages, settled, steps }...
    const run = (pages, leader, w, limit) => {
        let r = { pages: pages, settled: false };
        let n = 0;
        while (n < limit && !r.settled) { r = step(r.pages, leader, w, settings, 1 / 60); n++; }
        return Object.assign(r, { steps: n });
    };
    // The smallest gap between any two boxes (pages and the leader)...
    const minGap = (pages, leader) => {
        const all = pages.concat([leader]);
        let least = Infinity;
        for (let i = 0; i < all.length; i++) for (let j = i + 1; j < all.length; j++) {
            const gx = Math.abs(all[i].x - all[j].x) - size.width;
            const gy = Math.abs(all[i].y - all[j].y) - size.height;
            least = Math.min(least, Math.max(gx, gy));
        }
        return least;
    };

    // Six pages heaped on the leader: they spread, keep the gap, settle...
    const leader = still(800, 450);
    const heap = [0, 1, 2, 3, 4, 5].map(() => still(800, 450));
    const before = JSON.stringify(heap);
    const spread = run(heap, leader, world(), 1200);
    assertEqual(spread.settled, true, "heap settles");
    assertEqual(minGap(spread.pages, leader) >= settings.gap - 0.5, true, "no overlap, gap kept");
    assertEqual(JSON.stringify(heap), before, "inputs untouched");
    // ...close to the leader: within three boxes...
    assertEqual(spread.pages.every(p => Math.hypot(p.x - 800, p.y - 450) < 3 * 60 + 3 * settings.gap), true, "cluster stays near the leader");

    // A leader in the top-right corner: every page whole on the monitor...
    const corner = still(1600 - 20 - 12, 30 + 12);
    const walled = run([0, 1, 2, 3].map(() => still(corner.x, corner.y)), corner, world(), 1200);
    assertEqual(walled.pages.every(p => p.x - 20 >= 0 && p.x + 20 <= 1600 && p.y - 30 >= 0 && p.y + 30 <= 900), true, "walls hold");
    assertEqual(walled.settled, true, "a cornered flock settles");
    assertEqual(minGap(walled.pages, corner) >= settings.gap - 0.5, true, "a cornered flock keeps the gap");
    // ...also six pages coming from mid-screen to a top-right anchor...
    const anchored = { x: 1600 - 20 - 20, y: 20 + 30, vx: 0, vy: 0 };
    const arriving = run([0, 1, 2, 3, 4, 5].map(i => still(600 + i * 60, 500)), anchored, world(), 1200);
    assertEqual(arriving.settled, true, "flock arriving at a corner anchor settles");

    // A cursor next to a settled page pushes it away...
    const target = spread.pages[0];
    const cursor = { x: target.x + 25, y: target.y };
    const fled = step(spread.pages, leader, world(cursor), settings, 1 / 60);
    assertEqual(fled.pages[0].x < target.x, true, "flee: page moves away from the cursor");
    assertEqual(fled.settled, false, "flee: not settled while the cursor is close");
    assertEqual(nearAny(spread.pages, cursor, size, 40), true, "nearAny: cursor beside a page");
    assertEqual(nearAny(spread.pages, { x: 100, y: 100 }, size, 40), false, "nearAny: cursor far away");

    // A leader moving right: the pages trail behind (left of it)...
    let moving = { pages: spread.pages, settled: false };
    for (let n = 0; n < 120; n++) {
        const lead = { x: 400 + n * 5, y: 450, vx: 300, vy: 0 };
        moving = step(moving.pages, lead, world(), settings, 1 / 60);
    }
    const meanX = moving.pages.reduce((sum, p) => sum + p.x, 0) / moving.pages.length;
    assertEqual(meanX < 400 + 119 * 5, true, "trail: pages behind a moving leader");
    assertEqual(moving.settled, false, "moving leader: not settled");

    // Hovered (frozen): a moving flock eases to a stop, without heading home...
    const rushing = spread.pages.map(p => Object.assign({}, p, { x: p.x + 300, vx: -800, vy: 0 }));
    const frozen = Object.assign({}, settings, { frozen: true });
    let braking = { pages: rushing, settled: false };
    let k = 0;
    while (k < 300 && !braking.settled) { braking = step(braking.pages, leader, world(), frozen, 1 / 60); k++; }
    assertEqual(braking.settled, true, "frozen: eases to a stop");
    assertEqual(braking.pages.every((p, i) => p.x > spread.pages[i].x + 150), true, "frozen: stops short, no pull home");

    // Fold: every page flies into the leader and tucks; unfold bursts them
    // out again, apart and settled...
    let folding = { pages: spread.pages, settled: false };
    let f = 0;
    const foldSettings = Object.assign({}, settings, { folded: true });
    while (f < 600 && !folding.settled) { folding = step(folding.pages, leader, world(), foldSettings, 1 / 60); f++; }
    assertEqual(folding.settled, true, "fold: settles");
    assertEqual(folding.pages.every(p => p.tucked && p.x === 800 && p.y === 450), true, "fold: every page tucked on the leader");
    const movedLeader = still(900, 500);
    const riding = step(folding.pages, movedLeader, world(), foldSettings, 1 / 60);
    assertEqual(riding.pages.every(p => p.x === 900 && p.y === 500), true, "fold: tucked pages ride the leader");
    const unfolded = run(riding.pages, movedLeader, world(), 1200);
    assertEqual(unfolded.settled, true, "unfold: settles");
    assertEqual(unfolded.pages.some(p => p.tucked), false, "unfold: none tucked");
    assertEqual(minGap(unfolded.pages, movedLeader) >= settings.gap - 0.5, true, "unfold: burst out apart");
    assertEqual(unfolded.pages.every(p => p.reveal === 1), true, "unfold: every page fully shown");
    // Reveal only grows while flocking: a shown page passing near the
    // leader keeps its size...
    const near = unfolded.pages.map((p, i) => i === 0 ? Object.assign({}, p, { x: movedLeader.x + 5, y: movedLeader.y }) : p);
    assertEqual(step(near, movedLeader, world(), settings, 1 / 60).pages[0].reveal, 1, "reveal: no shrink near the leader");

    // A pinned page stays put and the others keep clear of it...
    const pinned = spread.pages.map((p, i) => i === 0 ? Object.assign({}, p, { x: 300, y: 300, pinned: true }) : p);
    const held = run(pinned, leader, world(), 1200);
    assertEqual([held.pages[0].x, held.pages[0].y], [300, 300], "pinned page doesn't move");
    assertEqual(held.settled, true, "the rest settle around a pinned page");

    console.log(`Flock self-check passed (heap settled in ${spread.steps} steps)`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
