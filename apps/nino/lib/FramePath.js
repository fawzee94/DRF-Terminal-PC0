// Frame path: a rounded frame inset inside a card, as SVG path text, with
// a gap in the middle of its bottom line (where a symbol sits). Pure
// functions. Reusable: no QML, no project config.

// The frame for a width×height card with corner `radius`: `inset` from the
// top, left and right edges, `bottomInset` from the bottom, and a `gap`
// px wide at the bottom centre. "" when the frame has no room...
function framePath(width, height, radius, inset, bottomInset, gap) {
    // The frame's own box...
    const left = inset, top = inset, right = width - inset, bottom = height - bottomInset;
    if (right <= left || bottom <= top) return "";
    // Corners parallel to the card's, never negative, never past half a side...
    const r = Math.min(Math.max(radius - inset, 0), (right - left) / 2, (bottom - top) / 2);
    // The gap fits in the straight part of the bottom line...
    const half = Math.min(Math.max(gap, 0), right - left - 2 * r) / 2;
    const middle = (left + right) / 2;
    // From just right of the gap, round the frame, to just left of it...
    return [
        `M ${middle + half} ${bottom}`,
        `L ${right - r} ${bottom}`, arc(r, right, bottom - r),
        `L ${right} ${top + r}`, arc(r, right - r, top),
        `L ${left + r} ${top}`, arc(r, left, top + r),
        `L ${left} ${bottom - r}`, arc(r, left + r, bottom),
        `L ${middle - half} ${bottom}`
    ].join(" ");
}

// One rounded corner of radius r, ending at (x, y)...
function arc(r, x, y) {
    return `A ${r} ${r} 0 0 0 ${x} ${y}`;
}

// ---- Self-check (run: node lib/FramePath.js) ----

function runSelfCheck() {
    assertEqual(framePath(100, 160, 10, 4, 10, 12),
        "M 56 150 L 90 150 A 6 6 0 0 0 96 144 L 96 10 A 6 6 0 0 0 90 4 L 10 4 A 6 6 0 0 0 4 10 L 4 144 A 6 6 0 0 0 10 150 L 44 150",
        "card");
    assertEqual(framePath(100, 160, 2, 4, 10, 12),
        "M 56 150 L 96 150 A 0 0 0 0 0 96 150 L 96 4 A 0 0 0 0 0 96 4 L 4 4 A 0 0 0 0 0 4 4 L 4 150 A 0 0 0 0 0 4 150 L 44 150",
        "radius below inset");
    assertEqual(framePath(6, 160, 10, 4, 10, 12), "", "too small");
    assertEqual(framePath(100, 160, 10, 4, 10, 500).indexOf("M 90 150 L 90 150"), 0, "gap clamped");
    assertEqual(framePath(100, 160, 10, 4, 10, 0).indexOf("M 50 150"), 0, "no gap");
    console.log("FramePath self-check passed");
}

function assertEqual(actual, expected, label) {
    if (actual !== expected) throw new Error(`[FramePath self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
