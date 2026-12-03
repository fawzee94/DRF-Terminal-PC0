// Stepping through a list of names in order, wrapping round — e.g. a
// keybind that cycles states. Pure functions. Reusable: no QML, no
// project config.

// One step of a configured cycle: the next allowed name after `current`,
// or "" if none. Warns, naming `label`, about names it skips or an empty
// list...
function step(list, current, allowed, label) {
    // Config lists can arrive array-like, not real arrays (lore.md L8)...
    const cleaned = clean(Array.from(list), allowed);
    if (cleaned.bad.length > 0) console.warn(`[Cycle] ${label}: unknown ${cleaned.bad.join(", ")} skipped (known: ${allowed.join(", ")})`);
    if (cleaned.list.length === 0) console.warn(`[Cycle] ${label}: nothing to cycle through`);
    return next(cleaned.list, current);
}

// The name after `current`, back to the first after the last. Not in the
// list: the first. Empty list: ""...
function next(list, current) {
    if (list.length === 0) return "";
    const at = list.indexOf(current);
    // Not found is -1, so -1 + 1 lands on the first too...
    return list[(at + 1) % list.length];
}

// Keep only allowed names, in order; the rest come back as `bad`...
function clean(list, allowed) {
    return {
        list: list.filter(name => allowed.indexOf(name) !== -1),
        bad: list.filter(name => allowed.indexOf(name) === -1)
    };
}

// ---- Self-check (run: node lib/Cycle.js) ----

function runSelfCheck() {
    const sizes = ["mini", "regular", "full"];
    assertEqual(next(sizes, "full"), "mini", "wraps");
    assertEqual(next(sizes, "mini"), "regular", "middle");
    assertEqual(next(["anchor", "cursor"], "free"), "anchor", "not in list → first");
    assertEqual(next([], "mini"), "", "empty → nothing");
    assertEqual(clean(["mini", "huge", "full"], sizes), { list: ["mini", "full"], bad: ["huge"] }, "clean drops bad");
    assertEqual(clean(["full", "mini", "full"], sizes).list, ["full", "mini", "full"], "duplicates kept in order");
    const input = ["mini", "huge"];
    clean(input, sizes);
    assertEqual(input, ["mini", "huge"], "input untouched");
    assertEqual(step(["huge", "full"], "full", sizes, "t"), "full", "step skips bad");
    assertEqual(step([], "full", sizes, "t"), "", "step empty");
    console.log("Cycle self-check passed");
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[Cycle self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
