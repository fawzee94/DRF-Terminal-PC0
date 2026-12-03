// Grid packing: how many fixed-size cells fit in a box, where that grid
// sits inside the box, and which cell each item takes. Items are placed in
// list order, each at its own size (`cells`, [w, h]) in the first free
// spot that fits, or not at all (CSS Grid's auto-placement).
// Pure functions over plain numbers and shapes.
// Reusable: no QML, no project config.

// How many whole cells fit in a box, after keeping `padding` clear on
// every side? Cells are `cellWidth` × `cellHeight`, `gap` apart, so n
// cells need n·cell + (n−1)·gap — columns from the width, rows from the
// height...
function gridSize(width, height, cellWidth, cellHeight, cellGap, padding) {
    return {
        columns: cellsAlong(width - 2 * padding, cellWidth, cellGap),
        rows: cellsAlong(height - 2 * padding, cellHeight, cellGap)
    };
}

// Where the grid's top-left corner sits inside the box: the pixels the
// grid doesn't use are shared out by `alignment.horizontal` / `.vertical`...
function gridOrigin(width, height, grid, cellWidth, cellHeight, cellGap, padding, alignment) {
    const leftoverX = width - 2 * padding - spanPx(grid.columns, cellWidth, cellGap);
    const leftoverY = height - 2 * padding - spanPx(grid.rows, cellHeight, cellGap);
    return {
        x: padding + alignShare(leftoverX, alignment.horizontal),
        y: padding + alignShare(leftoverY, alignment.vertical)
    };
}

// Place every entry in list order. Each gets { col, row, cells }
// or null (nothing fits). `fill` lets later entries go back into gaps
// left earlier; without it, the search only moves forward. Separators
// (an entry's `separator`: "break", "row" or "cell") shape the rest; see
// packCard. Last, each band of rows slides its contents together by
// `rowAlignment` (alignRows)...
function pack(grid, entries, fill, rowAlignment) {
    return packCard(grid, entries, fill, rowAlignment).placements;
}

// Deck: cards of placements, each in entry order (null = not on this
// card). Every card packs what earlier cards left over; an entry that
// fits on no empty card is skipped rather than making endless empty cards.
// Always at least one card...
function pages(grid, entries, fill, rowAlignment) {
    const cards = [];
    // Entry indexes still looking for a card...
    let waiting = entries.map((e, i) => i);
    while (true) {
        const packed = packCard(grid, waiting.map(i => entries[i]), fill, rowAlignment);
        // Back into full entry order, null where this card doesn't hold it...
        const card = entries.map(() => null);
        waiting.forEach((i, k) => { card[i] = packed.placements[k]; });
        // A separator this card dealt with (even by dropping it) never waits...
        const left = waiting.filter((i, k) => !packed.used[k]);
        // A card that placed nothing only counts if it's the first one...
        // A card counts only if it shows something (or is the first one);
        // dropping a separator is progress, but not a card of its own...
        const placedSome = packed.placements.some(p => p !== null);
        const progress = left.length < waiting.length;
        if (placedSome || cards.length === 0) cards.push(card);
        if (!progress || left.length === 0) return cards;
        waiting = left;
    }
}

// Scroll: the same columns, with rows enough for every entry stacked one
// under another (each at its own height), so nothing runs out of room...
function tallGrid(grid, entries) {
    let rows = 0;
    // A break takes no room of its own...
    for (const item of entries) rows += item.separator === "break" ? 0 : item.cells[1];
    return { columns: grid.columns, rows: rows };
}

// How many rows the placements reach down to (0 when nothing is placed)...
function usedRows(placements) {
    let rows = 0;
    for (const p of placements) if (p !== null) rows = Math.max(rows, p.row + p.cells[1]);
    return rows;
}

// One card: every entry in order → { placements, used }; `used[i]` says
// entry i is dealt with on this card (placed, or a separator dropped).
// Separators:
//   break — no cell; the next entry starts on a new row, below all so far.
//   row   — a whole row below all so far (spans every column, never slid).
//   cell  — an empty 1×1, placed like a module.
// A fenced separator (`fence`) is a floor: with `fill`, no later entry
// goes back before it. Unfenced, only the entry right after starts there.
// A separator with no module before it, or none after it, on this card
// is dropped (no empty first row, no trailing line)...
function packCard(grid, entries, fill, rowAlignment) {
    // Which cells are taken — built fresh here, so nothing handed in is edited...
    const taken = [];
    for (let row = 0; row < grid.rows; row++) taken.push(new Array(grid.columns).fill(false));
    // Where the forward-only search starts: the last placed top-left...
    let cursor = { col: 0, row: 0 };
    // Where a backfilling search starts: moved on by fences...
    let floor = { col: 0, row: 0 };
    // Where the very next entry starts, set by a separator...
    let next = null;
    const placements = [];
    const used = [];
    for (const item of entries) {
        const kind = item.separator || "";
        if (kind !== "" && !placedModule(entries, placements)) {
            // Nothing above it on this card: dropped, no effect...
            placements.push(null);
            used.push(true);
            continue;
        }
        const start = kind === "break" || kind === "row"
            ? { col: 0, row: usedRows(placements) }
            : next || (fill ? floor : cursor);
        const placement = kind === "break" ? null
            : kind === "row" ? placeRow(grid, taken, start)
            : placeOne(item, grid, taken, start);
        if (placement !== null) claim(taken, placement, kind === "row" || item.fullRow, grid);
        placements.push(placement);
        used.push(placement !== null || kind === "break");
        if (kind === "") next = null;
        if (placement !== null) cursor = { col: Math.floor(placement.col), row: placement.row };
        if (kind === "" || !used[used.length - 1]) continue;
        // Where entries after the separator start...
        const after = kind === "break" ? start
            : kind === "row" ? { col: 0, row: placement.row + 1 }
            : { col: placement.col + 1, row: placement.row };
        next = after;
        cursor = after;
        if (item.fence) floor = after;
    }
    const trimmed = dropTrailing(entries, placements);
    return { placements: alignRows(trimmed, entries, grid, rowAlignment), used: used };
}

// Has any module (not a separator) been placed yet?
function placedModule(entries, placements) {
    return placements.some((p, i) => p !== null && !entries[i].separator);
}

// A row separator: the first empty whole row at or after `start`...
function placeRow(grid, taken, start) {
    const spot = findBand([grid.columns, 1], grid, taken, start);
    return spot === null ? null : { col: 0, row: spot.row, cells: [grid.columns, 1] };
}

// Separators with no module placed after them become null (new list)...
function dropTrailing(entries, placements) {
    let moduleAfter = false;
    const out = placements.slice();
    for (let i = out.length - 1; i >= 0; i--) {
        if (out[i] === null) continue;
        if (!entries[i].separator) moduleAfter = true;
        else if (!moduleAfter) out[i] = null;
    }
    return out;
}

// One entry at its size: the first spot that fits, or null...
function placeOne(item, grid, taken, start) {
    const spot = item.fullRow
        ? findBand(item.cells, grid, taken, start)
        : findSpot(item.cells, grid, taken, start);
    return spot === null ? null : { col: spot.col, row: spot.row, cells: item.cells };
}

// The first free w×h spot, row by row, left to right, from `start` on...
function findSpot(cells, grid, taken, start) {
    for (let row = start.row; row < grid.rows; row++) {
        for (let col = row === start.row ? start.col : 0; col < grid.columns; col++) {
            if (isFree(taken, col, row, cells[0], cells[1], grid)) return { col: col, row: row };
        }
    }
    return null;
}

// A full-row entry: the first band of empty whole rows, at or after
// `start` (alignRows slides it later, as its own band)...
function findBand(cells, grid, taken, start) {
    // A band begins at column 0, so a start part-way along a row skips that row...
    const firstRow = start.col === 0 ? start.row : start.row + 1;
    for (let row = firstRow; row < grid.rows; row++) {
        if (isFree(taken, 0, row, grid.columns, cells[1], grid) && cells[0] <= grid.columns) {
            return { col: 0, row: row };
        }
    }
    return null;
}

// Each band of rows slides its contents together by `alignment` (may be
// half a cell): the space left at the band's two ends is shared out, gaps
// inside stay. Rows tied by an entry spanning them form one band. Row
// separators span the grid and never move. Moved ones are new objects...
function alignRows(placements, entries, grid, alignment) {
    const out = placements.slice();
    for (const band of bandsOf(placements, entries)) {
        const left = Math.min.apply(null, band.map(i => placements[i].col));
        const right = Math.max.apply(null, band.map(i => placements[i].col + placements[i].cells[0]));
        const shift = alignShare(grid.columns - (right - left), alignment) - left;
        for (const i of band) out[i] = { col: placements[i].col + shift, row: placements[i].row, cells: placements[i].cells };
    }
    return out;
}

// Placed entries (row separators left out) grouped into bands: lists of
// indexes whose rows meet, directly or through others...
function bandsOf(placements, entries) {
    let bands = [];
    placements.forEach((p, i) => {
        if (p === null || entries[i].separator === "row") return;
        // Every band this one touches joins it...
        const touching = bands.filter(band => band.some(j => rowsMeet(p, placements[j])));
        const merged = [i].concat(...touching);
        bands = bands.filter(band => touching.indexOf(band) === -1).concat([merged]);
    });
    return bands;
}

// Mark a placement's cells taken; a full-row entry takes its whole rows...
function claim(taken, placement, fullRow, grid) {
    const col = fullRow ? 0 : placement.col;
    const width = fullRow ? grid.columns : placement.cells[0];
    for (let row = placement.row; row < placement.row + placement.cells[1]; row++) {
        for (let c = col; c < col + width; c++) taken[row][c] = true;
    }
}

// Do two placements share at least one row?
function rowsMeet(a, b) {
    return a.row < b.row + b.cells[1] && b.row < a.row + a.cells[1];
}

// Is every cell of a w×h rectangle inside the grid and free?
function isFree(taken, col, row, w, h, grid) {
    if (col + w > grid.columns || row + h > grid.rows) return false;
    for (let r = row; r < row + h; r++) {
        for (let c = col; c < col + w; c++) {
            if (taken[r][c]) return false;
        }
    }
    return true;
}

// Whole cells along one side (never fewer than none)...
function cellsAlong(length, cell, cellGap) {
    return Math.max(0, Math.floor((length + cellGap) / (cell + cellGap)));
}

// Pixels n cells span, gaps between them included...
function spanPx(count, cell, cellGap) {
    return count > 0 ? count * cell + (count - 1) * cellGap : 0;
}

// How much of the leftover goes before: none, half, or all of it...
function alignShare(leftover, alignment) {
    if (alignment === "start") return 0;
    if (alignment === "end") return leftover;
    return leftover / 2;
}

// Guarded the way lore.md L39 asks: `module` doesn't exist in QML's JS engine...
if (typeof module !== "undefined") {
    module.exports = { gridSize, gridOrigin, pack, pages, tallGrid, usedRows };
}

// Throw-on-mismatch check — console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[GridPack self-check] ${label}: got ${a}, expected ${e}`);
}

// A size in cells, [width, height]...
function one(w, h) {
    return [w, h];
}

// A packable entry of that size...
function entry(cells, extra) {
    const result = { cells: cells, fullRow: false };
    for (const key of Object.keys(extra || {})) result[key] = extra[key];
    return result;
}

// The same alignment on both axes...
function both(alignment) {
    return { horizontal: alignment, vertical: alignment };
}

// Just the col/row of each placement (null stays null)...
function spots(placements) {
    return placements.map(p => (p === null ? null : [p.col, p.row]));
}

function runSelfCheck() {
    // --- How many cells fit ---
    assertEqual(gridSize(132, 132, 40, 40, 4, 0), { columns: 3, rows: 3 }, "size: exact fit");
    assertEqual(gridSize(130, 90, 40, 40, 4, 0), { columns: 3, rows: 2 }, "size: rounded down");
    assertEqual(gridSize(20, 30, 40, 40, 4, 8), { columns: 0, rows: 0 }, "size: too small, none");
    assertEqual(gridSize(148, 148, 40, 40, 4, 8), { columns: 3, rows: 3 }, "size: padding taken off");
    // Wide, flat cells: columns from the width, rows from the height...
    assertEqual(gridSize(132, 90, 40, 20, 4, 0), { columns: 3, rows: 3 }, "size: non-square cells");

    // --- Where the grid sits ---
    const g32 = { columns: 3, rows: 2 };
    assertEqual(gridOrigin(140, 100, g32, 40, 40, 4, 0, both("center")), { x: 6, y: 8 }, "origin: centred");
    assertEqual(gridOrigin(140, 100, g32, 40, 40, 4, 8, both("start")), { x: 8, y: 8 }, "origin: start");
    assertEqual(gridOrigin(140, 100, g32, 40, 40, 4, 0, both("end")), { x: 12, y: 16 }, "origin: end");
    assertEqual(gridOrigin(140, 100, g32, 40, 40, 4, 0, { horizontal: "end", vertical: "start" }), { x: 12, y: 0 }, "origin: per axis");
    // Non-square: each axis's leftover from its own cell size...
    assertEqual(gridOrigin(140, 100, { columns: 3, rows: 3 }, 40, 20, 4, 0, both("center")), { x: 6, y: 16 }, "origin: non-square cells");

    // --- The author's example: 3×3, five modules ---
    const g33 = { columns: 3, rows: 3 };
    const example = [entry(one(2, 2)), entry(one(1, 1)), entry(one(5, 1)), entry(one(3, 1)), entry(one(1, 1))];
    assertEqual(spots(pack(g33, example, true, "center")),
        [[0, 0], [2, 0], null, [0, 2], [2, 1]], "example: backfill on");
    assertEqual(spots(pack(g33, example, false, "center")),
        [[0, 0], [2, 0], null, [0, 2], null], "example: backfill off");

    // --- Too big: hidden, never shrunk; the next one still places ---
    const tooBig = pack({ columns: 2, rows: 1 }, [entry(one(1, 1)), entry(one(2, 2)), entry(one(1, 1))], true, "start");
    assertEqual([spots(tooBig), tooBig[0].cells], [[[0, 0], null, [1, 0]], [1, 1]], "too big: hidden");

    // --- Full row: owns its row, keeps its shape, aligned ---
    const rowPair = [entry(one(2, 1), { fullRow: true }), entry(one(1, 1))];
    assertEqual(spots(pack({ columns: 4, rows: 2 }, rowPair, true, "center")), [[1, 0], [1.5, 1]], "fullRow: centred");
    assertEqual(spots(pack({ columns: 4, rows: 2 }, rowPair, true, "end")), [[2, 0], [3, 1]], "fullRow: end");
    assertEqual(spots(pack({ columns: 3, rows: 2 }, rowPair, true, "center")), [[0.5, 0], [1, 1]], "fullRow: half cell");
    // Too wide: hidden, and doesn't block the next one...
    assertEqual(spots(pack({ columns: 3, rows: 2 },
        [entry(one(5, 1), { fullRow: true }), entry(one(1, 1))], true, "center")), [null, [1, 0]], "fullRow: too wide");

    // --- Alone in its rows: slid by rowAlignment ---
    assertEqual(spots(pack({ columns: 4, rows: 2 }, [entry(one(1, 1))], true, "end")), [[3, 0]], "lone: single, end");
    assertEqual(spots(pack({ columns: 4, rows: 2 }, [entry(one(1, 1))], true, "start")), [[0, 0]], "lone: single, start");
    assertEqual(spots(pack({ columns: 3, rows: 2 }, [entry(one(2, 2)), entry(one(1, 1)), entry(one(1, 1))], true, "end")),
        [[0, 0], [2, 0], [2, 1]], "lone: tall shares a row");
    assertEqual(spots(pack({ columns: 3, rows: 2 }, [entry(one(3, 1)), entry(one(1, 1))], true, "center")),
        [[0, 0], [1, 1]], "lone: full width");
    // A 2×1 row 0, B 2×1 → row 1, C backfills row 0 beside A: A not alone, B is...
    assertEqual(spots(pack({ columns: 3, rows: 2 }, [entry(one(2, 1)), entry(one(2, 1)), entry(one(1, 1))], true, "end")),
        [[0, 0], [1, 1], [2, 0]], "lone: backfill");
    assertEqual(spots(pack({ columns: 2, rows: 1 }, [entry(one(5, 1)), entry(one(1, 1))], true, "end")),
        [null, [1, 0]], "lone: nulls");

    // --- No cells at all ---
    assertEqual(spots(pack({ columns: 0, rows: 0 }, example, true, "center")),
        [null, null, null, null, null], "empty grid");

    // --- Deck: what doesn't fit goes on the next card ---
    const five = [entry(one(1, 1)), entry(one(1, 1)), entry(one(1, 1)), entry(one(1, 1)), entry(one(1, 1))];
    assertEqual(pages({ columns: 2, rows: 1 }, five, true, "start").map(spots), [
        [[0, 0], [1, 0], null, null, null],
        [null, null, [0, 0], [1, 0], null],
        [null, null, null, null, [0, 0]]], "pages: three cards");
    // Too big for any card: skipped, no extra empty card...
    assertEqual(pages({ columns: 2, rows: 1 }, [entry(one(5, 1)), entry(one(1, 1)), entry(one(1, 1))], true, "start").map(spots),
        [[null, [0, 0], [1, 0]]], "pages: too big skipped");
    assertEqual(pages(g33, example, true, "center"), [pack(g33, example, true, "center")], "pages: all fit, one card");
    assertEqual(pages(g33, [], true, "center"), [[]], "pages: empty list, one empty card");
    // Backfill off: each card searches forward only...
    assertEqual(pages(g33, example, false, "center").map(spots), [
        [[0, 0], [2, 0], null, [0, 2], null],
        [null, null, null, null, [1, 0]]], "pages: backfill off");

    // --- Scroll: a grid tall enough for everything stacked ---
    assertEqual(tallGrid({ columns: 3, rows: 2 }, [entry(one(2, 2)), entry(one(1, 3))]),
        { columns: 3, rows: 5 }, "tallGrid: each entry's height");
    assertEqual(usedRows(pack({ columns: 2, rows: 10 }, five, true, "start")), 3, "usedRows: three rows");
    assertEqual(usedRows([null, null]), 0, "usedRows: nothing placed");

    // --- Separators ---
    const g43 = { columns: 4, rows: 3 };
    const sep = (kind, fence) => entry(one(1, 1), { separator: kind, fence: fence === undefined ? kind !== "cell" : fence });
    const m = () => entry(one(1, 1));
    assertEqual(spots(pack(g43, [m(), sep("break"), m()], true, "start")), [[0, 0], null, [0, 1]], "break: new row");
    assertEqual(spots(pack(g43, [m(), sep("break"), sep("break"), m()], true, "start")), [[0, 0], null, null, [0, 1]], "two breaks: one new row");
    const rowPack = pack(g43, [m(), sep("row"), m()], true, "start");
    assertEqual([spots(rowPack), rowPack[1].cells], [[[0, 0], [0, 1], [0, 2]], [4, 1]], "row: whole row between");
    assertEqual(spots(pack(g43, [entry(one(3, 1)), sep("break"), m(), m()], true, "start")),
        [[0, 0], null, [0, 1], [1, 1]], "fenced break: no backfill above");
    assertEqual(spots(pack(g43, [entry(one(3, 1)), sep("break", false), m(), m()], true, "start")),
        [[0, 0], null, [0, 1], [3, 0]], "unfenced break: only the next one starts below");
    assertEqual(spots(pack(g43, [entry(one(3, 1)), sep("row"), m()], false, "start")), [[0, 0], [0, 1], [0, 2]], "row without fill");
    assertEqual(spots(pack(g43, [sep("row"), m(), sep("row")], true, "start")), [null, [0, 0], null], "leading / trailing rows dropped");
    assertEqual(spots(pack(g43, [sep("break"), m()], true, "start")), [null, [0, 0]], "leading break: nothing");
    assertEqual(spots(pack(g43, [m(), sep("cell"), m()], true, "start")), [[0, 0], [1, 0], [2, 0]], "cell: one empty cell");
    assertEqual(spots(pack(g43, [m(), sep("row"), sep("break"), m()], true, "start")), [[0, 0], [0, 1], null, [0, 2]], "row + break both kept");
    assertEqual(spots(pack(g43, [m(), sep("row")], true, "end")), [[3, 0], null], "dropped row: module alone, slid");
    assertEqual(spots(pack(g43, [m(), sep("row"), m()], true, "end")), [[3, 0], [0, 1], [3, 2]], "row not slid, modules still alone");
    // Deck: a trailing row on card 1 is dropped there and never waits for card 2...
    const deckList = [m(), m(), m(), m(), sep("row"), m()];
    assertEqual(pages({ columns: 4, rows: 1 }, deckList, true, "start").map(spots), [
        [[0, 0], [1, 0], [2, 0], [3, 0], null, null],
        [null, null, null, null, null, [0, 0]]], "pages: trailing row dropped, no third card");
    assertEqual(tallGrid(g43, [m(), sep("break"), m()]), { columns: 4, rows: 2 }, "tallGrid: a break adds no rows");
    // A card that only dropped a separator (the module after it fits nowhere) is no card...
    assertEqual(pages({ columns: 4, rows: 1 }, [m(), m(), m(), m(), sep("row"), entry(one(5, 1))], true, "start").length, 1,
        "pages: no empty card for a dropped separator");

    // --- Rows aligned as bands: a row's contents slide together ---
    const g52 = { columns: 5, rows: 2 };
    const four = [m(), m(), m(), m()];
    assertEqual(spots(pack(g52, four, true, "center")), [[0.5, 0], [1.5, 0], [2.5, 0], [3.5, 0]], "band: four centred");
    assertEqual(spots(pack(g52, four, true, "end")), [[1, 0], [2, 0], [3, 0], [4, 0]], "band: four at the end");
    // A tall entry ties its rows: they slide as one...
    assertEqual(spots(pack(g52, [entry(one(2, 2)), m(), m()], true, "center")), [[0.5, 0], [2.5, 0], [3.5, 0]], "band: tall ties rows");
    // A cell separator is content; a row separator never moves...
    assertEqual(spots(pack(g43, [m(), sep("cell"), m()], true, "center")), [[0.5, 0], [1.5, 0], [2.5, 0]], "band: cell counts");
    assertEqual(spots(pack({ columns: 5, rows: 3 }, [m(), sep("row"), m(), m()], true, "center")), [[2, 0], [0, 1], [1.5, 2], [2.5, 2]],
        "band: row separator stays, rows around it centred");
    // A partly full last row is centred on its own...
    assertEqual(spots(pack({ columns: 3, rows: 2 }, [m(), m(), m(), m()], true, "center")), [[0, 0], [1, 0], [2, 0], [1, 1]], "band: last row centred");

    // --- Entries are never changed ---
    const before = JSON.stringify(example);
    pack(g33, example, true, "center");
    assertEqual(JSON.stringify(example), before, "entries untouched");
    console.log("GridPack self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
