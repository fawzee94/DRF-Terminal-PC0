// Wheel steps: turning a stream of wheel deltas (mouse notches, or a
// touchpad's small fractions of one) into whole steps, and stepping
// through pages one at a time. Pure functions. Reusable: no QML, no
// project config.

// Add a wheel delta to what's been collected. Every full `notch` (120 for
// Qt) is one step, signed like the delta; the remainder waits for more...
function accumulate(total, delta, notch) {
    const sum = total + delta;
    // trunc, not floor: rounds towards 0 both ways, so −130 is −1 step, rest −10...
    const steps = Math.trunc(sum / notch);
    return { steps: steps, rest: sum - steps * notch };
}

// One page on (`direction` 1) or back (−1) among `count` pages, stopping
// at both ends (no wrapping round)...
function nextPage(page, count, direction) {
    if (count <= 1) return 0;
    return Math.max(0, Math.min(count - 1, page + (direction > 0 ? 1 : -1)));
}

// ---- Self-check (run: node lib/WheelSteps.js) ----

function runSelfCheck() {
    assertEqual(accumulate(0, -120, 120), { steps: -1, rest: 0 }, "one notch down");
    assertEqual(accumulate(0, 240, 120), { steps: 2, rest: 0 }, "two notches up");
    assertEqual(accumulate(0, 40, 120), { steps: 0, rest: 40 }, "touchpad: not yet");
    assertEqual(accumulate(100, 40, 120), { steps: 1, rest: 20 }, "touchpad: adds up");
    assertEqual(accumulate(-110, -20, 120), { steps: -1, rest: -10 }, "down, rest kept");
    assertEqual(accumulate(60, -80, 120), { steps: 0, rest: -20 }, "direction change cancels out");
    assertEqual(nextPage(0, 3, 1), 1, "forward");
    assertEqual(nextPage(2, 3, 1), 2, "forward stops at the last");
    assertEqual(nextPage(2, 3, -1), 1, "back");
    assertEqual(nextPage(0, 3, -1), 0, "back stops at the first");
    assertEqual(nextPage(0, 1, 1), 0, "one page");
    assertEqual(nextPage(0, 0, 1), 0, "no pages");
    console.log("WheelSteps self-check passed");
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[WheelSteps self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
