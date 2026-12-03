// Straight-line glide toward a target, one frame at a time: speeds up
// over easeMs, cruises at `speed`, slows to land. Both axes move together
// along the line. A new target mid-glide keeps the current speed.
// Pure: point, target and speed in, next point and speed out.
// Reusable: no QML, no project config.

// One frame of travel. dt in seconds, speeds in px/s, easeMs in ms.
// catchUp (per second, optional): the further behind, the faster it
// cruises — distance × catchUp, never below `speed`. 0 = always `speed`.
// Returns { x, y, velocity, done } — done once it has landed...
function glideStep(pos, target, velocity, dt, speed, easeMs, catchUp) {
    const dx = target.x - pos.x;
    const dy = target.y - pos.y;
    const dist = Math.hypot(dx, dy);
    // Already there: land now (the braking maths below would be 0 × Infinity)...
    if (dist === 0) return { x: target.x, y: target.y, velocity: 0, done: true };
    // A frame with no time in it moves nothing (instant easing × 0 would be NaN)...
    if (dt <= 0) return { x: pos.x, y: pos.y, velocity: velocity, done: false };
    // Cruise speed for this frame: hurry when far behind...
    const cruise = Math.max(speed, dist * (catchUp || 0));
    // How hard it speeds up and brakes: from 0 to cruise in easeMs
    // (0 means instantly — Infinity makes the limits below drop out)...
    const accel = easeMs > 0 ? cruise / (easeMs / 1000) : Infinity;
    // This frame's speed: no faster than cruise, than speeding up allows,
    // or than it can still stop from in the distance left...
    const v = Math.min(cruise, velocity + accel * dt, Math.sqrt(2 * accel * dist));
    // Arriving this frame (or already there): land exactly...
    if (v * dt >= dist) return { x: target.x, y: target.y, velocity: 0, done: true };
    // Otherwise step along the straight line by this frame's distance...
    const step = v * dt / dist;
    return { x: pos.x + dx * step, y: pos.y + dy * step, velocity: v, done: false };
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { glideStep };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
        throw new Error(`[Glide self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    const origin = { x: 0, y: 0 };
    // No easing: full speed at once, along the 3-4-5 line, both axes together...
    assertEqual(glideStep(origin, { x: 300, y: 400 }, 0, 0.1, 1000, 0),
        { x: 60, y: 80, velocity: 1000, done: false }, "straight line, both axes");
    // Close enough to arrive this frame: lands exactly on the target...
    assertEqual(glideStep(origin, { x: 3, y: 4 }, 1000, 0.1, 1000, 0),
        { x: 3, y: 4, velocity: 0, done: true }, "lands on target");
    // Easing in: 1000ms to reach 1000px/s, so 100px/s after 0.1s...
    assertEqual(glideStep(origin, { x: 300, y: 400 }, 0, 0.1, 1000, 1000),
        { x: 6, y: 8, velocity: 100, done: false }, "eases in");
    // Easing out: 5px left at 1000px/s with 1000px/s² braking → slowed to 100...
    assertEqual(glideStep(origin, { x: 0, y: 5 }, 1000, 0.01, 1000, 1000),
        { x: 0, y: 1, velocity: 100, done: false }, "eases out");
    // Catch-up: 1000px behind with catchUp 5/s → hurries at 5000px/s...
    assertEqual(glideStep(origin, { x: 0, y: 1000 }, 0, 0.1, 1000, 0, 5),
        { x: 0, y: 500, velocity: 5000, done: false }, "catch-up hurries when far");
    // ...but never slower than `speed` when close...
    assertEqual(glideStep(origin, { x: 0, y: 150 }, 0, 0.1, 1000, 0, 5),
        { x: 0, y: 100, velocity: 1000, done: false }, "catch-up floor is speed");
    // Already there with no easing: lands, rather than 0 × Infinity = NaN...
    assertEqual(glideStep({ x: 5, y: 5 }, { x: 5, y: 5 }, 0, 0.016, 20, 0, 8),
        { x: 5, y: 5, velocity: 0, done: true }, "already there, easeMs 0");
    // A zero-length frame moves nothing (Infinity × 0 would be NaN)...
    assertEqual(glideStep(origin, { x: 300, y: 400 }, 0, 0, 1000, 0, 0),
        { x: 0, y: 0, velocity: 0, done: false }, "zero-length frame, easeMs 0");
    // Infinite speed, no easing: lands in one step (follow style "none")...
    assertEqual(glideStep(origin, { x: 300, y: 400 }, 0, 0.016, Infinity, 0, 0),
        { x: 300, y: 400, velocity: 0, done: true }, "infinite speed jumps");
    console.log("Glide self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
