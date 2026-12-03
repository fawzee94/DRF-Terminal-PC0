// Recipe maths for the timed animation shapes (Tween, Pulse, Hold): turn
// one 0→1 progress value into the values a target should show.
// Pure: recipe and progress in, plain object of property → value out.
// Reusable: no QML, no project config.

// A recipe's values at this progress. Recipe: [{ property, to, rest }] —
// 0 is the resting look, 1 the "away" look. Progress can overshoot past 1
// with curves like outBack, and the values overshoot with it...
function blend(recipe, progress) {
    const values = {};
    for (const step of recipe) values[step.property] = step.rest + (step.to - step.rest) * progress;
    return values;
}

// Part-way from one set of values to another, key by key of `to`...
function between(from, to, progress) {
    const values = {};
    for (const key of Object.keys(to)) values[key] = from[key] + (to[key] - from[key]) * progress;
    return values;
}

// When a recipe is swapped (e.g. a config reload mid-animation): the
// properties only the old one touched, back at their rest values — or
// they'd stay stuck wherever the old recipe left them...
function dropped(oldRecipe, newRecipe) {
    const kept = newRecipe.map(step => step.property);
    const values = {};
    for (const step of oldRecipe) {
        if (kept.indexOf(step.property) === -1) values[step.property] = step.rest;
    }
    return values;
}

// Config curve name to Qt's Easing name: "outBack" → "OutBack"...
function easingName(curve) {
    return curve.charAt(0).toUpperCase() + curve.slice(1);
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { blend, between, dropped, easingName };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent).
// Numbers rounded so float noise (1.0400000001) doesn't fail it...
function assertEqual(actual, expected, label) {
    const round = (k, v) => typeof v === "number" ? Math.round(v * 1e6) / 1e6 : v;
    const a = JSON.stringify(actual, round);
    const e = JSON.stringify(expected, round);
    if (a !== e) {
        throw new Error(`[Recipe self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    const bump = [{ property: "scale", to: 1.08, rest: 1 }];
    assertEqual(blend(bump, 0), { scale: 1 }, "progress 0 is rest");
    assertEqual(blend(bump, 1), { scale: 1.08 }, "progress 1 is to");
    assertEqual(blend(bump, 0.5), { scale: 1.04 }, "half way");
    assertEqual(blend([{ property: "scale", to: 2, rest: 1 }], 1.1), { scale: 2.1 }, "overshoot");
    assertEqual(blend([], 0.5), {}, "empty recipe");
    assertEqual(between({ width: 200, height: 100 }, { width: 320, height: 200 }, 0.5),
        { width: 260, height: 150 }, "between half way");
    const lift = [{ property: "scale", to: 1.05, rest: 1 }, { property: "opacity", to: 0.85, rest: 1 }];
    assertEqual(dropped(lift, bump), { opacity: 1 }, "lift → bump resets opacity only");
    assertEqual(dropped(bump, []), { scale: 1 }, "→ none resets everything");
    assertEqual(dropped(bump, bump), {}, "same recipe resets nothing");
    assertEqual(easingName("outBack"), "OutBack", "outBack");
    assertEqual(easingName("linear"), "Linear", "linear");
    console.log("Recipe self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
