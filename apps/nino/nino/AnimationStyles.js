// Nino's animation menu: for each animated thing, what each style name
// does. Pure data plus two small lookups; the style names must match
// config/schema.json's lists (the self-check below makes sure).
//
// A recipe is [{ property, to, rest }]: `rest` is the normal look, `to`
// the "away" look (lib/Recipe.js). Cue properties are the channels in
// nino/Cues.qml (scale, opacity).

// What each style animates, per thing. "none" is always an empty recipe.
// launch: the look Nino starts from (played back to rest).
// close: the look Nino ends on...
const recipes = {
    stateChange: {
        // Values come from config `states`, not from here...
        none: [],
        morph: []
    },
    // Played in nino/Body.qml: the card goes away, swaps, comes back...
    deck: {
        none: [],
        tuck: [],
        flip: [],
        stack: []
    },
    placementChange: {
        none: [],
        bump: [{ property: "scale", to: 1.08, rest: 1 }],
        blink: [{ property: "opacity", to: 0.5, rest: 1 }]
    },
    dragHold: {
        none: [],
        zoom: [{ property: "scale", to: 1.08, rest: 1 }],
        lift: [{ property: "scale", to: 1.05, rest: 1 }, { property: "opacity", to: 0.85, rest: 1 }]
    },
    launch: {
        none: [],
        grow: [{ property: "scale", to: 0, rest: 1 }],
        fade: [{ property: "opacity", to: 0, rest: 1 }],
        pop: [{ property: "scale", to: 0, rest: 1 }, { property: "opacity", to: 0, rest: 1 }]
    },
    // Chase, not a recipe: styles turn into glide settings (followSettings)...
    follow: {
        none: [],
        glide: []
    },
    // Live, not a recipe: the squish follows the push, worked out in
    // nino/Cues.qml from animations.screenCross...
    screenCross: {
        none: [],
        splat: []
    },
    close: {
        none: [],
        shrink: [{ property: "scale", to: 0, rest: 1 }],
        fade: [{ property: "opacity", to: 0, rest: 1 }],
        pop: [{ property: "scale", to: 0, rest: 1 }, { property: "opacity", to: 0, rest: 1 }]
    }
};

// The recipe for one thing's style. Unknown → empty, with a warning (the
// schema should have caught it already)...
function recipe(thing, style) {
    const styles = recipes[thing] || {};
    if (!(style in styles)) {
        console.warn(`[AnimationStyles] no style "${style}" for ${thing}`);
        return [];
    }
    return styles[style];
}

// How long a thing's animation runs: "none" is instant...
function durationMs(settings) {
    return settings.style === "none" ? 0 : settings.durationMs;
}

// Glide settings for the follow chase, from animations.follow. Config
// speed is px per ms; Glide.js wants px per second. "none" = infinite
// speed, no easing: Glide lands in one step, a jump...
function followSettings(settings) {
    if (settings.style === "none") return { speed: Infinity, easeMs: 0, catchUp: 0 };
    return { speed: settings.speed * 1000, easeMs: settings.easeMs, catchUp: settings.catchUp };
}

// Guarded the way lore.md L39 asks: `module` does not exist in QML...
if (typeof module !== "undefined") {
    module.exports = { recipe, durationMs, followSettings, recipes };
}

// Throw-on-mismatch check (lore.md L38: console.assert is silent)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
        throw new Error(`[AnimationStyles self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    const ConfigTools = require("../lib/ConfigTools.js");
    const fs = require("fs");
    const schema = ConfigTools.parseJson(fs.readFileSync(__dirname + "/../config/schema.json", "utf8"));
    const things = schema.fields.animations.fields;
    // Every style the schema allows has a recipe, and the default is one of them...
    for (const thing of Object.keys(things)) {
        const style = things[thing].fields.style;
        assertEqual(Object.keys(recipes[thing] || {}), style.values, `${thing} styles match schema`);
        assertEqual(style.values.indexOf(style.default) !== -1, true, `${thing} default is a style`);
    }
    assertEqual(recipe("placementChange", "bump"), [{ property: "scale", to: 1.08, rest: 1 }], "bump");
    assertEqual(recipe("dragHold", "none"), [], "none is empty");
    assertEqual(durationMs({ style: "none", durationMs: 250 }), 0, "none is instant");
    assertEqual(durationMs({ style: "morph", durationMs: 250 }), 250, "duration passes through");
    assertEqual(followSettings({ style: "glide", speed: 0.02, easeMs: 120, catchUp: 8 }),
        { speed: 20, easeMs: 120, catchUp: 8 }, "glide converts px/ms to px/s");
    // Compared directly: JSON.stringify turns Infinity into null...
    assertEqual(followSettings({ style: "none", speed: 0.02, easeMs: 120, catchUp: 8 }).speed === Infinity, true,
        "none is infinite speed");
    console.log("AnimationStyles self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
