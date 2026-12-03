// Single or double click? Pure functions: handed a tap and what is
// pending, they say what fires now and what keeps waiting. Reusable: no
// QML, no project config. Buttons are "left", "middle" or "right"; a tap
// is { button, at (ms), x, y }; what fires is { name, x, y }.

// One tap arrives. A waiting tap of another button, or one too old, fires
// as a single first (fireOld). A second tap of the same button in time
// fires the double, at the first tap's spot. Otherwise the tap fires at
// once, or waits when a double is possible here (wantsDouble)...
function onTap(pending, tap, interval, wantsDouble) {
    const stale = pending !== null && (pending.button !== tap.button || tap.at - pending.at > interval);
    const fireOld = stale ? event(pending, false) : null;
    if (pending !== null && !stale) return { fireOld: null, fire: event(pending, true), pending: null };
    if (!wantsDouble) return { fireOld: fireOld, fire: event(tap, false), pending: null };
    return { fireOld: fireOld, fire: null, pending: tap };
}

// What fires for a tap: its gesture name at its spot...
function event(tap, isDouble) {
    return { name: gestureName(tap.button, isDouble), x: tap.x, y: tap.y };
}

// "left" → "left" or "doubleLeft"...
function gestureName(button, isDouble) {
    return isDouble ? "double" + button.charAt(0).toUpperCase() + button.slice(1) : button;
}

// ---- Self-check (run: node lib/Clicks.js) ----

function runSelfCheck() {
    const tap = (button, at) => ({ button: button, at: at, x: at, y: 1 });
    const name = e => (e === null ? null : e.name);

    let r = onTap(null, tap("left", 0), 400, false);
    assertEqual([name(r.fireOld), name(r.fire), r.pending], [null, "left", null], "single no double");

    r = onTap(null, tap("right", 0), 400, true);
    assertEqual([name(r.fire), r.pending.button], [null, "right"], "waits for a double");

    r = onTap(tap("right", 0), tap("right", 300), 400, true);
    assertEqual([name(r.fireOld), name(r.fire), r.fire.x, r.pending], [null, "doubleRight", 0, null], "double inside interval, at first spot");

    r = onTap(tap("left", 0), tap("left", 500), 400, true);
    assertEqual([name(r.fireOld), name(r.fire), r.pending.at], ["left", null, 500], "too slow = old single, new waits");

    r = onTap(tap("left", 0), tap("middle", 100), 400, false);
    assertEqual([name(r.fireOld), name(r.fire)], ["left", "middle"], "other button flushes old");

    assertEqual(gestureName("middle", true), "doubleMiddle", "gesture name");
    console.log("Clicks self-check passed");
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[Clicks self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
