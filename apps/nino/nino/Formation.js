// Fixed spots for cards around a leader card: the deck view's layouts.
// Pure functions. Every spot is a card's centre relative to the leader's
// centre (0, 0); cards are upright, all one size (the leader too).
//   rings  — rings around the leader, each holding as many as fit
//   spiral — one outward spiral from the leader
//   rows   — a grid centred on the leader, about square, growing as needed
// A spot whose card wouldn't be whole on the screen (with `gap` to spare)
// is skipped; cards past the last spot that fits are left out.

const layouts = ["rings", "spiral", "rows"];

// `count` cards of size { width, height } around a leader at the centre of
// an area { width, height } (the screen), `gap` px apart.
// { spots: [{ x, y }] (one per shown card), shown, tooMany }...
function slots(layout, count, size, gap, area) {
    // A spot is usable when the card is whole on the screen...
    const usable = p => fits(p, size, gap, area);
    const all = layout === "spiral" ? spiralSpots(count, size, gap, area, usable)
        : layout === "rows" ? rowSpots(count, size, gap, area, usable)
        : ringSpots(count, size, gap, area, usable);
    return { spots: all, shown: all.length, tooMany: all.length < count };
}

// Rings: each card is kept apart as a circle round its box (its diagonal),
// so no two touch whatever the angle. Ring k sits k steps out, its cards
// evenly spaced, the first straight above the leader, going clockwise...
function ringSpots(count, size, gap, area, usable) {
    const step = diagonal(size) + gap;
    const spots = [];
    for (let ring = 1; spots.length < count; ring++) {
        const radius = ring * step;
        if (radius > reach(area)) break;
        const fit = Math.floor(2 * Math.PI * radius / step);
        const need = Math.min(fit, count - spots.length);
        // A partly filled ring spreads its cards evenly round it; if some
        // of those spots are off the screen, the ring's spots
        // that are usable are shared out evenly instead...
        const even = aroundCircle(radius, need);
        const places = even.every(usable) ? even : spreadOut(aroundCircle(radius, fit).filter(usable), need);
        for (const p of places) spots.push(p);
    }
    return spots;
}

// Spiral (Archimedean: the radius grows evenly with the angle), one turn
// further out per card height. Walked in small steps: a card goes at the
// first point where it keeps `gap` from the leader and every card placed
// before it — as tight as the boxes allow...
function spiralSpots(count, size, gap, area, usable) {
    const growth = (Math.max(size.width, size.height) + gap) / (2 * Math.PI);
    const nudge = Math.min(size.width, size.height) / 8;
    const placed = [{ x: 0, y: 0 }];
    let angle = Math.PI;
    while (placed.length - 1 < count && growth * angle <= reach(area)) {
        const p = polar(growth * angle, angle);
        if (usable(p) && placed.every(q => apart(p, q, size, gap))) placed.push(p);
        // A few px further along the curve...
        angle += nudge / (growth * angle);
    }
    return placed.slice(1);
}

// Do two cards centred at p and q keep `gap` between their boxes?
function apart(p, q, size, gap) {
    return Math.abs(p.x - q.x) >= size.width + gap || Math.abs(p.y - q.y) >= size.height + gap;
}

// Rows: a grid with an odd number of columns and rows, so the leader sits
// in the middle cell; it grows a column pair then a row pair, keeping it
// about square. Cards fill the cells nearest the leader first...
function rowSpots(count, size, gap, area, usable) {
    const grid = gridFor(count + 1);
    const cells = [];
    for (let row = -grid.rows; row <= grid.rows; row++)
        for (let col = -grid.cols; col <= grid.cols; col++)
            if (row !== 0 || col !== 0) cells.push({ col: col, row: row });
    // Nearest first (ties: top to bottom, left to right — the sort keeps
    // the order they were listed in)...
    cells.sort((a, b) => cellDistance(a, size) - cellDistance(b, size));
    return cells.map(c => ({ x: c.col * (size.width + gap), y: c.row * (size.height + gap) }))
        .filter(usable).slice(0, count);
}

// The smallest odd × odd grid holding `cells`: half-widths { cols, rows }
// (a grid of 2 × cols + 1 columns). Columns grow first...
function gridFor(cells) {
    let cols = 0, rows = 0;
    while ((2 * cols + 1) * (2 * rows + 1) < cells) {
        if (cols <= rows) cols++;
        else rows++;
    }
    return { cols: cols, rows: rows };
}

// How far a cell's centre is from the leader's, in px squared...
function cellDistance(cell, size) {
    const x = cell.col * size.width, y = cell.row * size.height;
    return x * x + y * y;
}

// Up to `n` of `list`, picked evenly through it (all of it if it's shorter)...
function spreadOut(list, n) {
    if (list.length <= n) return list;
    const picked = [];
    for (let i = 0; i < n; i++) picked.push(list[Math.floor(i * list.length / n)]);
    return picked;
}

// `n` spots evenly around a circle, the first straight above, clockwise...
function aroundCircle(radius, n) {
    const spots = [];
    for (let i = 0; i < n; i++) spots.push(polar(radius, 2 * Math.PI * i / n));
    return spots;
}

// A point `radius` out at `angle` (0 = straight above, clockwise)...
function polar(radius, angle) {
    return { x: round(radius * Math.sin(angle)), y: round(-radius * Math.cos(angle)) };
}

// Is a card centred here whole on the screen, `gap` from its edges?
function fits(p, size, gap, area) {
    return Math.abs(p.x) + size.width / 2 + gap <= area.width / 2
        && Math.abs(p.y) + size.height / 2 + gap <= area.height / 2;
}

// Past this distance from the centre nothing can fit: half the screen's diagonal...
function reach(area) {
    return diagonal(area) / 2;
}

function diagonal(size) {
    return Math.sqrt(size.width * size.width + size.height * size.height);
}

// Whole tenths of a px: stable numbers for the self-check...
function round(v) {
    const r = Math.round(v * 10) / 10;
    return r === 0 ? 0 : r;
}

// ---- Self-check (run: node nino/Formation.js) ----
function runSelfCheck() {
    const card = { width: 30, height: 40 };     // diagonal 50
    const screen = { width: 1000, height: 800 };
    // Rings: ring 1 at 60 px (50 + gap 10) holds floor(2π·60 / 60) = 6;
    // 4 cards spread evenly over it, the first straight above...
    assertEqual(slots("rings", 4, card, 10, screen).spots,
        [{ x: 0, y: -60 }, { x: 60, y: 0 }, { x: 0, y: 60 }, { x: -60, y: 0 }], "rings: one ring");
    // 6 fill ring 1, the 7th starts ring 2 (120 px out)...
    const rings = slots("rings", 7, card, 10, screen);
    assertEqual([rings.shown, rings.spots[6]], [7, { x: 0, y: -120 }], "rings: second ring");
    // No card ever overlaps another or the leader...
    for (const layout of layouts) {
        const many = slots(layout, 40, card, 10, screen);
        assertEqual(many.shown, 40, `${layout}: 40 fit`);
        assertEqual(overlapping(many.spots.concat([{ x: 0, y: 0 }]), card), 0, `${layout}: no overlap`);
    }
    // Spiral: tighter than rings — 12 cards stay closer in than rings' 12...
    const farthest = spots => Math.max(...spots.map(p => Math.hypot(p.x, p.y)));
    assertEqual(farthest(slots("spiral", 12, card, 10, screen).spots) < farthest(slots("rings", 12, card, 10, screen).spots), true, "spiral: tight");
    // Rows: 2 cards → a 3 × 1 grid, left and right of the leader; 8 → 3 × 3...
    assertEqual(slots("rows", 2, card, 10, screen).spots, [{ x: -40, y: 0 }, { x: 40, y: 0 }], "rows: 3 × 1");
    assertEqual(slots("rows", 8, card, 10, screen).spots.length, 8, "rows: 3 × 3");
    assertEqual(gridFor(9), { cols: 1, rows: 1 }, "grid 3 × 3");
    assertEqual(gridFor(10), { cols: 2, rows: 1 }, "grid 5 × 3");
    assertEqual(gridFor(16), { cols: 2, rows: 2 }, "grid 5 × 5");
    // Too many for the screen: left out, tooMany...
    for (const layout of layouts) {
        const crowded = slots(layout, 50, card, 10, { width: 200, height: 200 });
        assertEqual([crowded.shown < 50, crowded.tooMany], [true, true], `${layout}: too many`);
        assertEqual(crowded.spots.every(p => fits(p, card, 10, { width: 200, height: 200 })), true, `${layout}: all on screen`);
    }
    // A wide, short screen: 2 tall cards can't go above and below the
    // leader, so they take the ring's spots that fit (left and right)...
    const tall = slots("rings", 2, { width: 220, height: 378 }, 24, { width: 1920, height: 1080 }).spots;
    assertEqual(tall.length, 2, "rings: partial ring on a short screen");
    // Unknown layout → rings; no cards → nothing...
    assertEqual(slots("nope", 4, card, 10, screen).spots, slots("rings", 4, card, 10, screen).spots, "unknown → rings");
    assertEqual(slots("rows", 0, card, 10, screen), { spots: [], shown: 0, tooMany: false }, "no cards");
    console.log("Formation self-check passed");
}

// How many pairs of boxes overlap (centres, one size)...
function overlapping(spots, size) {
    let n = 0;
    for (let i = 0; i < spots.length; i++)
        for (let j = i + 1; j < spots.length; j++)
            if (Math.abs(spots[i].x - spots[j].x) < size.width && Math.abs(spots[i].y - spots[j].y) < size.height) n++;
    return n;
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[Formation self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Guarded the way lore.md L39 asks: `module` doesn't exist in QML's JS engine...
if (typeof module !== "undefined") {
    module.exports = { slots, layouts };
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
