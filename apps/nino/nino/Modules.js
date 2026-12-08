// Modules: turn one config entry plus its module's module.json into what
// the grid packer and the view loader need, and check a loaded view
// against the contract Nino hands every view. Pure functions. ConfigTools
// is handed in, because a JS file importing another JS file breaks the
// node self-check (lore.md L39).

// What Nino hands every view; each view declares all of them...
const contract = ["cells", "options", "theme", "index"];
// Every gesture a view may list in its "taps"...
const gestures = ["left", "middle", "right", "doubleLeft", "doubleMiddle", "doubleRight"];
// The clicks that may open a module's card...
const openers = ["left", "right"];
// Card buttons Nino draws itself — a module's own can't take these names...
const reservedButtons = ["close", "follow"];
// Separator kinds, and the looks a row separator can have...
const separatorKinds = ["break", "row", "cell"];
const rowStyles = ["line", "blank"];

// One config entry (0-based list position `index`) and its module's
// parsed module.json (null if missing or unreadable) → a packable,
// loadable entry, or null with one warning saying why...
function resolveEntry(raw, index, manifest, entrySchema, ConfigTools) {
    const path = `modules[${index}]`;
    // Nino's own fields, defaulted and checked...
    const own = ConfigTools.validate(entrySchema, raw, path, noLoadFile);
    const view = findView(own, manifest, path);
    if (view === null) return null;
    // Everything else in the entry is the module's options...
    const optionSchema = { type: "object", fields: manifest.options || {} };
    const options = ConfigTools.validate(optionSchema, withoutKeys(raw, Object.keys(entrySchema.fields)), path, noLoadFile);
    // The click that opens the module's card belongs to the card...
    const card = cardOf(manifest, own.module);
    const taps = tapsOf(view.taps, path);
    return {
        index: index + 1,
        module: own.module,
        view: own.view,
        file: view.file,
        // The raw value, not own.size: an opaque field reads a string as a
        // file name, which would hide a leftover "small"...
        cells: cellsOf(raw !== null && typeof raw === "object" ? raw.size : undefined, view.size, path),
        fullRow: own.fullRow,
        options: options,
        taps: card === null ? taps : withoutOpener(taps, card.openOn, own.module, path),
        card: card,
        // The services this view asks for, and the module's own (name → file)...
        uses: usesOf(view.uses, path),
        services: servicesOf(manifest, own.module),
        serviceUses: serviceUsesOf(manifest, own.module),
        // An item view's source file (Items.js), "" for a plain view...
        items: itemsOf(view.items, path)
    };
}

// One entry of the config's "desktop" list (modules that run whatever
// the state) → a services user asking for every service its module has,
// with its options checked. Null with one warning if it can't run...
function resolveDesktop(raw, index, manifest, entrySchema, ConfigTools) {
    const path = `desktop[${index}]`;
    const own = ConfigTools.validate(entrySchema, raw, path, noLoadFile);
    const services = own.module !== "" && manifest !== null ? servicesOf(manifest, own.module) : {};
    const why = own.module === "" ? `needs a "module"`
        : manifest === null ? `no readable modules/${own.module}/module.json`
        : Object.keys(services).length === 0 ? `${own.module} has no services to run`
        : "";
    if (why !== "") {
        console.warn(`[Modules] ${path}: ${why}, skipped`);
        return null;
    }
    const optionSchema = { type: "object", fields: manifest.options || {} };
    return {
        index: index + 1,
        module: own.module,
        options: ConfigTools.validate(optionSchema, withoutKeys(raw, Object.keys(entrySchema.fields)), path, noLoadFile),
        uses: Object.keys(services),
        services: services,
        serviceUses: serviceUsesOf(manifest, own.module),
        desktop: true
    };
}

// Any entry of a state's list: a separator (it has "separator") or a module...
function resolveAny(raw, index, manifest, schemas, ConfigTools) {
    if (raw !== null && typeof raw === "object" && raw.hasOwnProperty("separator")) {
        return resolveSeparator(raw, index, schemas.separatorEntry, ConfigTools);
    }
    return resolveEntry(raw, index, manifest, schemas.moduleEntry, ConfigTools);
}

// A separator entry (from config, or an item source) → a packable entry:
// break / row / cell, a row's style, and its fence (break and row fence
// unless told not to, a cell only when told). Bad kind → null, warned...
function resolveSeparator(raw, index, separatorSchema, ConfigTools) {
    const path = `modules[${index}]`;
    const own = ConfigTools.validate(separatorSchema, raw, path, noLoadFile);
    if (separatorKinds.indexOf(own.separator) === -1) {
        console.warn(`[Modules] ${path}: separator must be one of ${separatorKinds.join(", ")}, skipped`);
        return null;
    }
    return {
        index: index + 1,
        separator: own.separator,
        style: own.separator === "row" ? rowStyleOf(own.style, path) : "",
        // The raw value: an opaque field reads a string as a file name...
        fence: fenceOf(raw.fence, own.separator !== "cell", path),
        // Every kind packs as one cell; GridPack widens a row to the grid...
        cells: [1, 1],
        fullRow: false,
        items: ""
    };
}

// A module's own services from its module.json: name → file. An entry
// without a file is dropped, warned...
function servicesOf(manifest, name) {
    const declared = manifest.services;
    if (declared === null || typeof declared !== "object" || Array.isArray(declared)) return {};
    const result = {};
    for (const service of Object.keys(declared)) {
        const file = serviceFile(declared[service]);
        if (file !== "") result[service] = file;
        else console.warn(`[Modules] ${name}: service "${service}" needs a file, ignored`);
    }
    return result;
}

// Each service's own "uses" (the { file, uses } form), for services that
// list any — e.g. idle's "wallpaper/wallpaper"...
function serviceUsesOf(manifest, name) {
    const declared = manifest.services;
    if (declared === null || typeof declared !== "object" || Array.isArray(declared)) return {};
    const result = {};
    for (const service of Object.keys(declared)) {
        const value = declared[service];
        if (value === null || typeof value !== "object" || value.uses === undefined) continue;
        const uses = usesOf(value.uses, `${name} service ${service}`);
        if (uses.length > 0) result[service] = uses;
    }
    return result;
}

// A service's file: "File.qml" or { "file": "File.qml", ... }; "" if neither...
function serviceFile(value) {
    if (typeof value === "string") return value;
    if (value !== null && typeof value === "object" && typeof value.file === "string") return value.file;
    return "";
}

// A view's or card's "uses": the service names it lists. Anything that
// isn't a list of names warns once, and the bad parts are dropped...
function usesOf(list, path) {
    if (list === undefined) return [];
    const good = Array.isArray(list) ? list.filter(n => typeof n === "string" && n !== "") : [];
    if (!Array.isArray(list) || good.length !== list.length)
        console.warn(`[Modules] ${path}: "uses" must be a list of service names`);
    return good;
}

// A module's context card from its module.json — { file, width, height,
// keyboard, openOn, uses } — or null: none declared, or a bad one (one warning
// naming the module). keyboard: false and openOn: "left" unless it says
// otherwise; a bad one of those warns and takes its default...
function cardOf(manifest, name) {
    if (manifest.card === undefined) return null;
    const card = cardFrom(manifest.card, name, "card");
    if (card === null) return null;
    return Object.assign({}, card, { openOn: cardOpener(manifest.card.openOn, name) });
}

// One of a module's other card kinds — module.json "cards": { <kind>:
// { file, width, height, keyboard, uses } }, opened by the module itself
// (a card view's openCard) — or null: not declared (warned) or bad...
function extraCardOf(manifest, name, kind) {
    const cards = manifest.cards;
    if (cards === undefined || cards === null || typeof cards !== "object" || !(kind in cards)) {
        console.warn(`[Modules] ${name}: no card kind "${kind}" in "cards"`);
        return null;
    }
    return cardFrom(cards[kind], name, `cards.${kind}`);
}

// A card's declaration → { file, width, height, fitHeight, keyboard, uses,
// buttons, frameButtons, popup }, or null with one warning when it lacks a
// file or has a bad size. A missing width / height is 0: Nino's default
// (config contextCards). `label` names it in warnings ("card", "cards.note")...
function cardFrom(card, name, label) {
    const good = card !== null && typeof card === "object" && typeof card.file === "string" && card.file !== ""
        && sizeOf(card.width) >= 0 && heightOf(card) >= 0;
    if (!good) {
        console.warn(`[Modules] ${name}: "${label}" needs a "file"; an optional "width" / "height" must be above 0 (or "height": "fit" with a "maxHeight" above 0), no card`);
        return null;
    }
    const popup = cardFlag(card.popup, false, `${name} ${label}`, "popup");
    // A popup (a menu) takes the keyboard and has no ● ▼, whatever it says...
    // "height": "fit" — the card is as tall as its view, up to maxHeight...
    return { file: card.file, width: sizeOf(card.width), height: heightOf(card), fitHeight: card.height === "fit",
        keyboard: popup || cardFlag(card.keyboard, false, `${name} ${label}`, "keyboard"), uses: usesOf(card.uses, `${name} ${label}`),
        buttons: buttonsOf(card.buttons, `${name} ${label}`),
        // Draw ● ▼ (popups don't)...
        frameButtons: !popup && cardFlag(card.frameButtons, true, `${name} ${label}`, "frameButtons"),
        popup: popup };
}

// A card's height in px: its "height", or for "fit" its "maxHeight"
// (the most it may grow to; required); 0 missing, -1 bad...
function heightOf(card) {
    return card.height === "fit" ? sizeOf(card.maxHeight === undefined ? null : card.maxHeight) : sizeOf(card.height);
}

// A size in px: missing → 0 (the default), above 0 → itself, else -1 (bad)...
function sizeOf(value) {
    if (value === undefined) return 0;
    return typeof value === "number" && value > 0 ? value : -1;
}

// A card's own buttons, drawn before ● ▼ — "buttons": [{ name, glyph }]
// → the good ones; "close" and "follow" are Nino's. Bad ones are dropped,
// one warning for the list...
function buttonsOf(list, path) {
    if (list === undefined) return [];
    const good = Array.isArray(list) ? list.filter(b => b !== null && typeof b === "object"
        && typeof b.name === "string" && b.name !== "" && reservedButtons.indexOf(b.name) === -1
        && typeof b.glyph === "string" && b.glyph !== "").map(b => ({ name: b.name, glyph: b.glyph })) : [];
    if (!Array.isArray(list) || good.length !== list.length)
        console.warn(`[Modules] ${path}: "buttons" must be a list of { name, glyph } (not ${reservedButtons.join(" / ")})`);
    return good;
}

// A card's true/false field: missing → its default; anything else warns, default...
function cardFlag(value, fallback, path, field) {
    if (typeof value === "boolean") return value;
    if (value !== undefined) console.warn(`[Modules] ${path}: "${field}" must be true or false, using ${fallback}`);
    return fallback;
}

// A card's "openOn": "left" or "right"; anything else warns, "left"...
function cardOpener(value, name) {
    if (value === undefined) return "left";
    if (openers.indexOf(value) !== -1) return value;
    console.warn(`[Modules] ${name}: card "openOn" must be ${openers.join(" or ")}, using "left"`);
    return "left";
}

// Does any state's modules list name this module? A module listed nowhere
// is inert: nothing may reach it (not even over IPC)...
function listedIn(states, name) {
    return Object.keys(states || {}).some(key => {
        const list = states[key].modules;
        return Array.isArray(list) && list.some(entry => entry !== null && typeof entry === "object" && entry.module === name);
    });
}

// A module with a card owns the click that opens it: that tap is
// dropped, with one warning...
function withoutOpener(taps, opener, name, path) {
    if (taps.indexOf(opener) === -1) return taps;
    console.warn(`[Modules] ${path}: ${name} has a card — "${opener}" opens it, "${opener}" tap ignored`);
    return taps.filter(gesture => gesture !== opener);
}

// The view an entry names, or null with a warning for whatever's missing...
function findView(own, manifest, path) {
    if (own.module === "" || own.view === "") {
        console.warn(`[Modules] ${path}: needs both "module" and "view", skipped`);
        return null;
    }
    if (manifest === null) {
        console.warn(`[Modules] ${path}: no readable modules/${own.module}/module.json, skipped`);
        return null;
    }
    const views = manifest.views || {};
    if (!views.hasOwnProperty(own.view)) {
        console.warn(`[Modules] ${path}: module "${own.module}" has no view "${own.view}", skipped`);
        return null;
    }
    // A broken module.json must cost only its own entry, not the whole grid...
    if (!isShape(views[own.view].size)) {
        console.warn(`[Modules] ${path}: ${own.module}/${own.view} needs a default "size" as [width, height] in whole cells, skipped`);
        return null;
    }
    return views[own.view];
}

// The cells an entry takes: its own "size" if it's whole cells, else the
// view's default (a bad one warns, naming the entry)...
function cellsOf(wanted, viewSize, path) {
    if (isShape(wanted)) return [wanted[0], wanted[1]];
    if (wanted !== undefined) console.warn(`[Modules] ${path}.size: expected [width, height] in whole cells, using the view's [${viewSize.join(", ")}]`);
    return [viewSize[0], viewSize[1]];
}

// A view's "taps" list, keeping only real gesture names (one warning
// for the rest). Missing = none...
function tapsOf(taps, path) {
    if (taps === undefined) return [];
    if (!Array.isArray(taps)) {
        console.warn(`[Modules] ${path}: "taps" must be a list of gestures, ignored`);
        return [];
    }
    const bad = taps.filter(name => gestures.indexOf(name) === -1);
    if (bad.length > 0) console.warn(`[Modules] ${path}: unknown taps ${bad.join(", ")} ignored (known: ${gestures.join(", ")})`);
    return taps.filter(name => gestures.indexOf(name) !== -1);
}

// An item view's source: a file name inside the module, else "" (warned)...
function itemsOf(file, path) {
    if (file === undefined || file === "") return "";
    if (typeof file !== "string" || file.indexOf("/") !== -1 || file.indexOf("..") !== -1) {
        console.warn(`[Modules] ${path}: "items" must be a file name in the module, ignored`);
        return "";
    }
    return file;
}

// Which contract names a loaded view doesn't have...
function missingContract(item, names) {
    return names.filter(name => !(name in item));
}

// Two whole, positive numbers of cells?
function isShape(value) {
    return value !== undefined && value !== null && value.length === 2
        && Number.isInteger(value[0]) && Number.isInteger(value[1])
        && value[0] > 0 && value[1] > 0;
}

// A new object with some keys left out (the original isn't touched)...
function withoutKeys(object, keys) {
    const result = {};
    for (const key of Object.keys(object || {})) {
        if (keys.indexOf(key) === -1) result[key] = object[key];
    }
    return result;
}

// Module files never point at other files...
// A row's look: one of the styles, else "line" (warned)...
function rowStyleOf(style, path) {
    if (rowStyles.indexOf(style) !== -1) return style;
    console.warn(`[Modules] ${path}: row style must be one of ${rowStyles.join(", ")}, using "line"`);
    return "line";
}

// true / false (quoted too); left out → the kind's default; else warned...
function fenceOf(value, fallback, path) {
    if (value === true || value === "true") return true;
    if (value === false || value === "false") return false;
    if (value !== undefined) console.warn(`[Modules] ${path}: "fence" must be true or false, using ${fallback}`);
    return fallback;
}

function noLoadFile() {
    return undefined;
}

// Guarded the way lore.md L39 asks: `module` doesn't exist in QML's JS engine...
if (typeof module !== "undefined") {
    module.exports = { resolveEntry, resolveDesktop, resolveAny, resolveSeparator, cardOf, extraCardOf, servicesOf, serviceUsesOf, usesOf, listedIn, missingContract, contract };
}

// Throw-on-mismatch check — console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Modules self-check] ${label}: got ${a}, expected ${e}`);
}

// Collects console.warn calls made during `fn`...
function captureWarnings(fn) {
    const original = console.warn;
    const messages = [];
    console.warn = (...args) => messages.push(args.join(" "));
    try {
        fn();
    } finally {
        console.warn = original;
    }
    return messages;
}

function runSelfCheck() {
    const ConfigTools = require("../lib/ConfigTools.js");
    const fs = require("fs");
    const schema = ConfigTools.parseJson(fs.readFileSync(__dirname + "/../config/schema.json", "utf8"));
    const entrySchema = schema.moduleEntry;
    const timekeeping = {
        views: { digitalClock: { file: "DigitalClock.qml", size: [2, 1] } },
        options: { format: { type: "string", default: "HH:mm" } }
    };
    const resolve = (raw, index, manifest) => resolveEntry(raw, index, manifest, entrySchema, ConfigTools);

    // Defaults: the view's size, not a full row, the module's option defaults...
    assertEqual(resolve({ module: "timekeeping", view: "digitalClock" }, 0, timekeeping), {
        index: 1, module: "timekeeping", view: "digitalClock", file: "DigitalClock.qml",
        cells: [2, 1], fullRow: false, options: { format: "HH:mm" }, taps: [], card: null,
        uses: [], services: {}, serviceUses: {}, items: ""
    }, "defaults");

    // An item view keeps its source file; one that could leave the module is dropped...
    const mango = { views: { windowIcon: { file: "WindowIcon.qml", items: "WindowItems.qml", size: [1, 1] },
        bad: { file: "B.qml", items: "../x.qml", size: [1, 1] } } };
    assertEqual(resolve({ module: "mango", view: "windowIcon" }, 0, mango).items, "WindowItems.qml", "items kept");
    let badItems = null;
    const itemWarnings = captureWarnings(() => { badItems = resolve({ module: "mango", view: "bad" }, 0, mango); });
    assertEqual([badItems.items, itemWarnings.length], ["", 1], "items outside the module dropped, warned");


    // Nino's fields never reach the options; quoted bools are read...
    const raw = { module: "timekeeping", view: "digitalClock", size: [3, 1], fullRow: "true", format: "HH:mm:ss" };
    const rawCopy = JSON.stringify(raw);
    const big = resolve(raw, 1, timekeeping);
    assertEqual([big.cells, big.fullRow, big.options], [[3, 1], true, { format: "HH:mm:ss" }], "own fields vs options");
    assertEqual(JSON.stringify(raw), rawCopy, "raw entry untouched");

    // Skipped, with one warning naming the entry...
    let warnings = captureWarnings(() => assertEqual(resolve({ module: "nope", view: "x" }, 2, null), null, "missing module"));
    if (warnings.length !== 1 || warnings[0].indexOf("modules[2]") === -1) throw new Error("missing module: one warning naming modules[2]");
    warnings = captureWarnings(() => assertEqual(resolve({ module: "timekeeping", view: "analog" }, 0, timekeeping), null, "unknown view"));
    if (warnings.length !== 1) throw new Error("unknown view: one warning");
    warnings = captureWarnings(() => assertEqual(resolve({ view: "digitalClock" }, 0, timekeeping), null, "empty module"));
    if (warnings.length !== 1) throw new Error("empty module: one warning");

    // An entry's size that isn't whole cells: one warning, the view's size...
    for (const [size, label] of [[[0, 1], "zero"], [[1.5, 1], "half cell"], ["small", "old name"], [[2], "one number"]]) {
        warnings = captureWarnings(() => assertEqual(resolve({ module: "timekeeping", view: "digitalClock", size: size }, 5, timekeeping).cells, [2, 1], label));
        if (warnings.length !== 1 || warnings[0].indexOf("modules[5]") === -1) throw new Error(`${label}: one warning naming modules[5]`);
    }

    // A view whose own size is broken is skipped, naming the entry —
    // one bad drop-in module must not blank the others...
    const broken = (size) => ({ views: { v: { file: "V.qml", size: size } } });
    for (const [size, label] of [[[1], "one number"], [["2", 1], "text"], [[1.5, 1], "half cell"], [undefined, "no size"]]) {
        warnings = captureWarnings(() => assertEqual(resolve({ module: "m", view: "v" }, 3, broken(size)), null, label));
        if (warnings.length !== 1 || warnings[0].indexOf("modules[3]") === -1) throw new Error(`${label}: one warning naming modules[3]`);
    }

    // Taps: the gestures a view takes from Nino's body clicks...
    const tapper = (taps) => ({ views: { v: { file: "V.qml", size: [1, 1], taps: taps } } });
    assertEqual(resolve({ module: "m", view: "v" }, 0, tapper(["left", "doubleRight"])).taps, ["left", "doubleRight"], "taps copied");
    warnings = captureWarnings(() => {
        assertEqual(resolve({ module: "m", view: "v" }, 4, tapper(["left", "triple", "Right"])).taps, ["left"], "bad tap names dropped");
    });
    if (warnings.length !== 1 || warnings[0].indexOf("modules[4]") === -1) throw new Error("bad tap names: one warning naming modules[4]");
    warnings = captureWarnings(() => assertEqual(resolve({ module: "m", view: "v" }, 0, tapper("left")).taps, [], "taps not a list"));
    if (warnings.length !== 1) throw new Error("taps not a list: one warning");

    // The contract: which handed-in properties a view forgot to declare...
    assertEqual(missingContract({ cells: 1, options: 1 }, contract),
        ["theme", "index"], "missing contract names");
    // A module's card: good → itself, keyboard off and opened by left-click
    // unless it says otherwise; none or bad → null (bad warns once)...
    const goodCard = { file: "Card.qml", width: 120, height: 197, fitHeight: false, keyboard: false, uses: [], buttons: [], frameButtons: true, popup: false, openOn: "left" };
    assertEqual(cardOf({ card: { file: "Card.qml", width: 120, height: 197 } }, "t"), goodCard, "card defaults");
    const keyboardCard = { file: "Card.qml", width: 240, height: 320, fitHeight: false, keyboard: true, uses: [], buttons: [], frameButtons: true, popup: false, openOn: "right" };
    assertEqual(cardOf({ card: keyboardCard }, "t"), keyboardCard, "keyboard card, right click");
    // A bad keyboard or openOn: one warning each, its default...
    warnings = captureWarnings(() => assertEqual(cardOf({ card: Object.assign({}, goodCard, { openOn: "middle", keyboard: "yes" }) }, "t"),
        goodCard, "bad keyboard / openOn"));
    if (warnings.length !== 2) throw new Error("bad keyboard / openOn: one warning each");
    assertEqual(cardOf({}, "t"), null, "no card");
    // No size → 0 each (the config default fills it); only height given...
    assertEqual([cardOf({ card: { file: "C.qml" } }, "t").width, cardOf({ card: { file: "C.qml" } }, "t").height], [0, 0], "card no size");
    assertEqual([cardOf({ card: { file: "C.qml", height: 300 } }, "t").width, cardOf({ card: { file: "C.qml", height: 300 } }, "t").height], [0, 300], "card height only");
    // Other card kinds: the declared one, defaults filled; missing or bad
    // → null, one warning...
    const extras = { cards: { note: { file: "Note.qml", width: 200, height: 240, keyboard: true, uses: ["notes"] }, bad: { file: "B.qml", width: "wide" } } };
    assertEqual(extraCardOf(extras, "t", "note"), { file: "Note.qml", width: 200, height: 240, fitHeight: false, keyboard: true, uses: ["notes"], buttons: [], frameButtons: true, popup: false }, "extra card");
    // Popups: no ● ▼; a bad flag warns and takes its default...
    const popup = extraCardOf({ cards: { popup: { file: "P.qml", width: 220, height: 90, frameButtons: false } } }, "t", "popup");
    assertEqual(popup.frameButtons, false, "no frame buttons");
    warnings = captureWarnings(() => assertEqual(extraCardOf({ cards: { popup: { file: "P.qml", width: 220, height: 90, frameButtons: "no" } } }, "t", "popup").frameButtons,
        true, "bad flag"));
    if (warnings.length !== 1) throw new Error("bad frameButtons: one warning");
    // A popup kind: keyboard on and ● ▼ off, whatever it says...
    const menu = extraCardOf({ cards: { menu: { file: "M.qml", width: 160, height: 90, popup: true, keyboard: false, frameButtons: true } } }, "t", "menu");
    assertEqual([menu.popup, menu.keyboard, menu.frameButtons], [true, true, false], "popup card");
    // Fit height: as tall as the view, up to maxHeight; no maxHeight → no card...
    const fit = extraCardOf({ cards: { m: { file: "M.qml", width: 160, height: "fit", maxHeight: 300 } } }, "t", "m");
    assertEqual([fit.height, fit.fitHeight], [300, true], "fit height");
    warnings = captureWarnings(() => assertEqual(extraCardOf({ cards: { m: { file: "M.qml", width: 160, height: "fit" } } }, "t", "m"), null, "fit without max"));
    if (warnings.length !== 1) throw new Error("fit without max: one warning");
    warnings = captureWarnings(() => assertEqual([extraCardOf(extras, "t", "nope"), extraCardOf({}, "t", "note"), extraCardOf(extras, "t", "bad")],
        [null, null, null], "missing / bad extra card"));
    if (warnings.length !== 3) throw new Error("missing / bad extra card: one warning each");
    // A card's own buttons: good ones kept; bad or reserved dropped, one warning...
    const plus = { name: "add", glyph: "+" };
    assertEqual(cardOf({ card: Object.assign({}, goodCard, { buttons: [plus] }) }, "t").buttons, [plus], "card buttons");
    warnings = captureWarnings(() => assertEqual(cardOf({ card: Object.assign({}, goodCard,
        { buttons: [plus, { name: "close", glyph: "x" }, { name: "b" }] }) }, "t").buttons, [plus], "bad buttons dropped"));
    if (warnings.length !== 1) throw new Error("bad buttons: one warning");
    warnings = captureWarnings(() => assertEqual(cardOf({ card: { file: "", width: 120, height: 197 } }, "t"), null, "bad card"));
    if (warnings.length !== 1) throw new Error("bad card: one warning");
    // A right-opened card takes right: a "right" tap is dropped, warned...
    const rightCard = { views: { v: { file: "V.qml", size: [1, 1], taps: ["left", "right"] } }, card: keyboardCard };
    warnings = captureWarnings(() => assertEqual(resolve({ module: "t", view: "v" }, 0, rightCard).taps, ["left"], "card takes right"));
    if (warnings.length !== 1) throw new Error("card takes right: one warning");
    // With a card, left-click is the card's: a "left" tap is dropped, warned...
    const withCard = { views: { v: { file: "V.qml", size: [1, 1], taps: ["left", "right"] } }, card: goodCard };
    warnings = captureWarnings(() => {
        const entry = resolve({ module: "t", view: "v" }, 0, withCard);
        assertEqual([entry.taps, entry.card], [["right"], goodCard], "card takes left");
    });
    if (warnings.length !== 1 || warnings[0].indexOf("modules[0]") === -1) throw new Error("card takes left: one warning naming modules[0]");
    // Listed in any state's modules — even one too small to show it...
    const states = { mini: { modules: [{ module: "launcher", view: "icon" }] }, full: { modules: [] }, odd: {} };
    assertEqual([listedIn(states, "launcher"), listedIn(states, "audio"), listedIn({}, "launcher")], [true, false, false], "listed in");
    // Services: name → file; a bad entry is dropped with a warning...
    warnings = captureWarnings(() => assertEqual(servicesOf({ services: { v: "V.qml", bad: 3, empty: "" } }, "m"),
        { v: "V.qml" }, "services"));
    if (warnings.length !== 2 || warnings[0].indexOf("m: service \"bad\"") === -1) throw new Error("bad services: one warning each");
    assertEqual([servicesOf({}, "m"), servicesOf({ services: "x" }, "m")], [{}, {}], "no services");
    // A service may be { file, uses }: servicesOf keeps its file,
    // serviceUsesOf its uses (string form: none)...
    const both = { services: { a: "A.qml", b: { file: "B.qml", uses: ["w/w"] } } };
    assertEqual([servicesOf(both, "m"), serviceUsesOf(both, "m")], [{ a: "A.qml", b: "B.qml" }, { b: ["w/w"] }], "object form");
    warnings = captureWarnings(() => assertEqual(servicesOf({ services: { c: { uses: [] } } }, "m"), {}, "object without file"));
    if (warnings.length !== 1) throw new Error("object without file: one warning");
    // Uses: a list of names; anything else dropped with one warning...
    warnings = captureWarnings(() => assertEqual(usesOf(["v", 2], "p"), ["v"], "uses"));
    if (warnings.length !== 1 || warnings[0].indexOf("p:") === -1) throw new Error("bad uses: one warning naming p");
    assertEqual(usesOf(undefined, "p"), [], "no uses");
    warnings = captureWarnings(() => assertEqual(usesOf("v", "p"), [], "uses not a list"));
    if (warnings.length !== 1) throw new Error("uses not a list: one warning");
    // A view and a card carry their uses, the entry its module's services...
    const served = { services: { tick: "T.qml" }, views: { v: { file: "V.qml", size: [1, 1], uses: ["tick", "cursor"] } },
        card: { file: "Card.qml", width: 120, height: 197, uses: ["tick"] } };
    const servedEntry = resolve({ module: "t", view: "v" }, 0, served);
    assertEqual([servedEntry.uses, servedEntry.services, servedEntry.card.uses], [["tick", "cursor"], { tick: "T.qml" }, ["tick"]],
        "uses and services resolved");

    // Separators: kind defaults, a fence per kind, a bad kind skipped...
    const sep = (raw, index) => resolveSeparator(raw, index, schema.separatorEntry, ConfigTools);
    assertEqual(sep({ separator: "row" }, 2), { index: 3, separator: "row", style: "line", fence: true,
        cells: [1, 1], fullRow: false, items: "" }, "row defaults");
    assertEqual([sep({ separator: "break" }, 0).fence, sep({ separator: "break" }, 0).style], [true, ""], "break: fenced, no style");
    assertEqual(sep({ separator: "cell" }, 0).fence, false, "cell: not fenced");
    assertEqual(sep({ separator: "cell", fence: true }, 0).fence, true, "cell: fence asked for");
    assertEqual(sep({ separator: "row", style: "blank", fence: "false" }, 0).style + sep({ separator: "row", fence: "false" }, 0).fence,
        "blankfalse", "blank row, quoted false");
    warnings = captureWarnings(() => assertEqual(sep({ separator: "wall" }, 4), null, "bad kind"));
    if (warnings.length !== 1 || warnings[0].indexOf("modules[4]") === -1) throw new Error("bad kind: one warning naming modules[4]");
    warnings = captureWarnings(() => assertEqual(sep({ separator: "row", style: "zigzag" }, 0).style, "line", "bad style → line"));
    if (warnings.length !== 1) throw new Error("bad style: one warning");
    // resolveAny picks the right one...
    const schemas = { moduleEntry: entrySchema, separatorEntry: schema.separatorEntry };
    assertEqual(resolveAny({ separator: "cell" }, 0, null, schemas, ConfigTools).separator, "cell", "resolveAny: separator");
    assertEqual(resolveAny({ module: "timekeeping", view: "digitalClock" }, 0, timekeeping, schemas, ConfigTools),
        resolve({ module: "timekeeping", view: "digitalClock" }, 0, timekeeping), "resolveAny: module");
    // A desktop entry: every service of the module, its options checked...
    const wallpaper = { services: { wallpaper: "Service.qml" }, options: { every: { type: "string", default: "15m" } } };
    const desk = (raw, index, manifest) => resolveDesktop(raw, index, manifest, schema.desktopEntry, ConfigTools);
    const deskRaw = { module: "wallpaper", every: "5m" };
    const deskCopy = JSON.stringify(deskRaw);
    assertEqual(desk(deskRaw, 0, wallpaper), { index: 1, module: "wallpaper", options: { every: "5m" },
        uses: ["wallpaper"], services: { wallpaper: "Service.qml" }, serviceUses: {}, desktop: true }, "desktop entry");
    assertEqual(JSON.stringify(deskRaw), deskCopy, "desktop raw untouched");
    assertEqual(desk({ module: "wallpaper" }, 0, wallpaper).options, { every: "15m" }, "desktop option default");
    // Missing module, no services, no module name: null, one warning naming desktop[i]...
    for (const [raw, manifest, label] of [[{ module: "nope" }, null, "missing module"],
        [{ module: "timekeeping" }, timekeeping, "no services"], [{}, wallpaper, "no module name"]]) {
        warnings = captureWarnings(() => assertEqual(desk(raw, 2, manifest), null, label));
        if (warnings.length !== 1 || warnings[0].indexOf("desktop[2]") === -1) throw new Error(`${label}: one warning naming desktop[2]`);
    }
    console.log("Modules self-check passed");
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
