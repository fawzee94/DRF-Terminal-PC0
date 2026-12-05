// Config tools: read the config dialect (JSON plus "#" line comments and
// trailing commas) and validate the result against a schema tree, filling
// defaults. Pure functions — the only outside contact is the `loadFile`
// function the caller hands to validate(), for split-file references.
// Reusable: no QML, no project paths.

// The entry point: look at what kind of thing the schema expects, and
// hand off to the one function that knows how to check/default a value
// of that type...
function validate(schemaNode, rawValue, path, loadFile) {
    // Nothing was supplied at all — the schema's own default answers,
    // cloned so nobody downstream can mutate the schema's copy...
    // An object has no default of its own: build it from an empty one, so
    // each of its fields falls back to its own default instead...
    if (rawValue === undefined && schemaNode.type === "object") return validateObject(schemaNode, {}, path, loadFile);
    if (rawValue === undefined) return cloneDefault(schemaNode.default);
    // Dispatch on the declared type...
    if (schemaNode.type === "object") return validateObject(schemaNode, rawValue, path, loadFile);
    if (schemaNode.type === "list") return validateList(schemaNode, rawValue, path, loadFile);
    if (schemaNode.type === "map") return validateMap(schemaNode, rawValue, path, loadFile);
    if (schemaNode.type === "number") return validateNumber(schemaNode, rawValue, path);
    if (schemaNode.type === "color") return validateColor(schemaNode, rawValue, path);
    if (schemaNode.type === "string") return validateString(schemaNode, rawValue, path);
    if (schemaNode.type === "choice") return validateChoice(schemaNode, rawValue, path);
    if (schemaNode.type === "bool") return validateBool(schemaNode, rawValue, path);
    if (schemaNode.type === "opaque") return validateOpaque(schemaNode, rawValue, path, loadFile);
    // An unrecognised type in the schema itself is a typo in schema.json,
    // not a user config mistake — say so and hand the value back as-is...
    warn(`[ConfigTools] ${path || "(root)"}: unknown schema type "${schemaNode.type}"`);
    return rawValue;
}

// A shared block with an override on top, as a new object: where both
// hold an object, the two merge key by key; anything else (a list, a
// value, a missing key) — the override wins whole. Neither input is
// touched...
function merge(base, over) {
    if (!isPlainObject(base) || !isPlainObject(over)) return cloneDefault(over === undefined ? base : over);
    const result = cloneDefault(base);
    for (const key of Object.keys(over)) result[key] = merge(base[key], over[key]);
    return result;
}

// An object field: the raw value may itself be a filename (a split-file
// reference) rather than inline data, then every declared field is
// validated in turn...
function validateObject(schemaNode, rawValue, path, loadFile) {
    // Follow a string reference if there is one; otherwise this is already
    // the real data...
    let resolved = resolveIfReference(rawValue, path, loadFile);
    // Duck-typed per lore.md L8: a real object here might not pass
    // `Array.isArray`-style checks once it's crossed a boundary, so this
    // only rules out "missing" or "actually a list", not "isn't exactly a
    // plain object"...
    if (resolved === undefined || resolved === null || isArrayLike(resolved)) {
        warn(`[ConfigTools] ${path || "(root)"}: expected an object, using {}`);
        resolved = {};
    }
    // Build the validated result one declared field at a time...
    const result = {};
    const fields = schemaNode.fields || {};
    for (const key of Object.keys(fields)) {
        result[key] = validate(fields[key], resolved[key], path ? `${path}.${key}` : key, loadFile);
    }
    return result;
}

// A list field: same split-file option, then every entry is checked
// against the one schema the list declares for its entries...
function validateList(schemaNode, rawValue, path, loadFile) {
    let resolved = resolveIfReference(rawValue, path, loadFile);
    // Duck-typed array check (lore.md L8) — `Array.isArray()` can read
    // false on a real array that crossed a property boundary, so this
    // checks shape (`length` plus `map`) instead of the built-in tag...
    if (resolved === undefined || !isArrayLike(resolved)) {
        warn(`[ConfigTools] ${path || "(root)"}: expected a list, using []`);
        resolved = [];
    }
    const entrySchema = schemaNode.entry || { type: "opaque" };
    return Array.from(resolved).map((entry, index) =>
        validate(entrySchema, entry, `${path}[${index}]`, loadFile));
}

// A map field: an object with any names as keys, every value checked
// against the one schema the map declares for its entries — a list
// with names instead of positions...
function validateMap(schemaNode, rawValue, path, loadFile) {
    let resolved = resolveIfReference(rawValue, path, loadFile);
    if (resolved === undefined || resolved === null || typeof resolved !== "object" || isArrayLike(resolved)) {
        warn(`[ConfigTools] ${path || "(root)"}: expected an object of named entries, using {}`);
        return {};
    }
    const entrySchema = schemaNode.entry || { type: "opaque" };
    const result = {};
    for (const name of Object.keys(resolved)) {
        result[name] = validate(entrySchema, resolved[name], `${path}.${name}`, loadFile);
    }
    return result;
}

// A number field: must already be a number (numbers are never a file
// reference), then clamped to its floor if one is declared...
function validateNumber(schemaNode, rawValue, path) {
    if (typeof rawValue !== "number") {
        warn(`[ConfigTools] ${path}: expected a number, using default`);
        return cloneDefault(schemaNode.default);
    }
    if (schemaNode.min !== undefined && rawValue < schemaNode.min) {
        warn(`[ConfigTools] ${path}: ${rawValue} is below minimum ${schemaNode.min}, clamping`);
        return schemaNode.min;
    }
    return rawValue;
}

// A color field: just has to be a string — no hex-format checking yet,
// that's more than this project needs today...
function validateColor(schemaNode, rawValue, path) {
    if (typeof rawValue !== "string") {
        warn(`[ConfigTools] ${path}: expected a color string, using default`);
        return cloneDefault(schemaNode.default);
    }
    return rawValue;
}

// A string field: any text at all, e.g. a screen name...
function validateString(schemaNode, rawValue, path) {
    // Not text? Warn and use the default...
    if (typeof rawValue !== "string") {
        warn(`[ConfigTools] ${path}: expected a string, using default`);
        return cloneDefault(schemaNode.default);
    }
    // Text is accepted as-is...
    return rawValue;
}

// A choice field: text that must be one of the schema's listed "values"...
function validateChoice(schemaNode, rawValue, path) {
    // In the allowed list? Accept it...
    if (schemaNode.values.indexOf(rawValue) !== -1) return rawValue;
    // Anything else (typo, wrong type): name the options and use the default...
    warn(`[ConfigTools] ${path}: "${rawValue}" is not one of ${schemaNode.values.join(" | ")}, using default`);
    return cloneDefault(schemaNode.default);
}

// A bool field: true/false, or the text "true"/"false" (easy to type
// quoted in config)...
function validateBool(schemaNode, rawValue, path) {
    if (rawValue === true || rawValue === "true") return true;
    if (rawValue === false || rawValue === "false") return false;
    warn(`[ConfigTools] ${path}: expected true or false, using default`);
    return cloneDefault(schemaNode.default);
}

// An opaque field: follow a split-file reference if there is one, but
// never inspect or validate what comes back — the schema for whatever's
// inside doesn't exist yet...
function validateOpaque(schemaNode, rawValue, path, loadFile) {
    const resolved = resolveIfReference(rawValue, path, loadFile);
    return resolved === undefined ? cloneDefault(schemaNode.default) : resolved;
}

// If the raw value is a plain string, treat it as "load this other file
// instead" — guarded against escaping the config folder — otherwise it's
// already the real value...
function resolveIfReference(rawValue, path, loadFile) {
    if (typeof rawValue !== "string") return rawValue;
    if (isTraversalUnsafe(rawValue)) {
        warn(`[ConfigTools] ${path}: refusing "${rawValue}" — must not contain ".."`);
        return undefined;
    }
    return loadFile(rawValue, path);
}

// Where warnings go while captureWarnings runs (null = the log)...
let warningSink = null;

// Runs `fn` and returns the warnings it made, instead of logging them
// (the caller decides). QML won't let console.warn be swapped out, so
// every warning here goes through warn() below...
function captureWarnings(fn) {
    // Remember an outer capture, so captures can nest...
    const outer = warningSink;
    const messages = [];
    warningSink = messages;
    try {
        fn();
    } finally {
        warningSink = outer;
    }
    return messages;
}

// The one function this file exists to provide: strip comments first (a
// comment can sit between a trailing comma and the brace it precedes, so
// commas can't be judged until comments are already gone), then strip
// trailing commas, then let the real JSON parser handle what's left...
function parseJson(text) {
    return JSON.parse(stripTrailingCommas(stripComments(text)));
}

// The line (1 = first) of the first spot that isn't valid config, 0 if
// none. JSON.parse in QML only says "Parse error", never where. Stripping
// keeps every newline, so the line matches the original file...
function errorLine(text) {
    const clean = stripTrailingCommas(stripComments(text));
    const bad = firstBadSpot(clean);
    return bad < 0 ? 0 : clean.slice(0, bad).split("\n").length;
}

// Walks plain JSON and returns where it first goes wrong, -1 if nowhere.
// `i` is the reading position, shared by the small readers inside...
function firstBadSpot(text) {
    let i = 0;
    function skipSpace() { while (i < text.length && /\s/.test(text[i])) i++; }
    // Each reader moves `i` past one piece and says if it was valid; on
    // false, `i` stays on the bad spot...
    function readString() {
        i++;
        while (i < text.length) {
            if (text[i] === "\\") i += 2;
            else if (text[i] === "\"") { i++; return true; }
            else i++;
        }
        return false;
    }
    // Items separated by commas up to `close`; `readItem` reads one...
    function readItems(close, readItem) {
        i++;
        skipSpace();
        if (text[i] === close) { i++; return true; }
        while (true) {
            if (!readItem()) return false;
            skipSpace();
            if (text[i] === ",") { i++; continue; }
            if (text[i] === close) { i++; return true; }
            return false;
        }
    }
    // An object entry: "key": value...
    function readEntry() {
        skipSpace();
        if (text[i] !== "\"" || !readString()) return false;
        skipSpace();
        if (text[i] !== ":") return false;
        i++;
        return readValue();
    }
    function readValue() {
        skipSpace();
        const char = text[i];
        if (char === "{") return readItems("}", readEntry);
        if (char === "[") return readItems("]", readValue);
        if (char === "\"") return readString();
        for (const word of ["true", "false", "null"]) {
            if (text.startsWith(word, i)) { i += word.length; return true; }
        }
        // A number: the longest valid one starting here...
        const number = /^-?(0|[1-9]\d*)(\.\d+)?([eE][+-]?\d+)?/.exec(text.slice(i));
        if (number === null) return false;
        i += number[0].length;
        return true;
    }
    if (!readValue()) return i;
    skipSpace();
    // Anything after the one top value is bad too...
    return i < text.length ? i : -1;
}

// Removes every "#...end of line" comment, but only outside strings...
function stripComments(text) {
    // Build the cleaned text up piece by piece...
    let result = "";
    // Track whether we're currently inside a "..." string...
    let inString = false;
    // Walk the text one character at a time...
    let i = 0;
    while (i < text.length) {
        const char = text[i];
        // A real quote flips whether we're inside a string...
        if (char === "\"" && !isEscapedQuote(text, i)) {
            inString = !inString;
            result += char;
            i++;
        // A "#" outside a string starts a comment — skip to the next line...
        } else if (!inString && char === "#") {
            while (i < text.length && text[i] !== "\n") i++;
            // Keep the newline itself, so line numbers in JSON.parse's own
            // error messages still line up with the original file...
            if (i < text.length) {
                result += "\n";
                i++;
            }
        // Anything else is kept as-is...
        } else {
            result += char;
            i++;
        }
    }
    return result;
}

// Removes a comma that's only there to make the last item trail nicely,
// i.e. one immediately followed by (only whitespace then) "}" or "]"...
function stripTrailingCommas(text) {
    let result = "";
    let inString = false;
    let i = 0;
    while (i < text.length) {
        const char = text[i];
        if (char === "\"" && !isEscapedQuote(text, i)) {
            inString = !inString;
            result += char;
            i++;
        // A comma outside a string might be a trailing one — peek ahead...
        } else if (!inString && char === ",") {
            let j = i + 1;
            while (j < text.length && /\s/.test(text[j])) j++;
            // If the next non-space character closes a list/object, drop
            // the comma; otherwise it's a real separator, keep it...
            if (j < text.length && (text[j] === "}" || text[j] === "]")) {
                i++;
            } else {
                result += char;
                i++;
            }
        } else {
            result += char;
            i++;
        }
    }
    return result;
}

// Logs a warning, or hands it to the capture running right now...
function warn(message) {
    if (warningSink === null) console.warn(message);
    else warningSink.push(message);
}

// A quote is "escaped" (part of the string's text, not its boundary) if
// an odd number of backslashes lead up to it...
function isEscapedQuote(text, pos) {
    return backslashesBefore(text, pos) % 2 === 1;
}

// Counts how many backslashes sit right before a position, going
// backwards...
function backslashesBefore(text, pos) {
    // Start the count at zero...
    let count = 0;
    // Start looking one character before the position given...
    let i = pos - 1;
    // Keep counting while we're still seeing backslashes...
    while (i >= 0 && text[i] === "\\") {
        count++;
        i--;
    }
    // Hand back how many were found...
    return count;
}

// A deep copy made purely of built-ins, so a schema's default object/list
// is never handed out as a shared, mutable reference...
function cloneDefault(value) {
    return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
}

// Lore.md L8: `Array.isArray()` lies once a real array has crossed a QML
// property boundary, even though it still behaves like one — so this
// checks the shape (a numeric `length`, a working `map`) instead of
// asking the engine what tag it was born with...
function isArrayLike(value) {
    return typeof value === "object" && value !== null
        && typeof value.length === "number" && typeof value.map === "function";
}

// A real key/value object: not missing, not a list...
function isPlainObject(value) {
    return typeof value === "object" && value !== null && !isArrayLike(value);
}

// Any name that could climb out of the config folder is refused outright...
function isTraversalUnsafe(name) {
    return name.indexOf("..") !== -1;
}

// Guarded the way lore.md L39 asks: `module` does not exist inside QML's
// JS engine, so this must never run there...
if (typeof module !== "undefined") {
    module.exports = { parseJson, validate, merge };
}

// Throw-on-mismatch check — not console.assert, which is a silent no-op on
// failure in both node and QML (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
        throw new Error(`[ConfigTools self-check] ${label}: got ${a}, expected ${e}`);
    }
}

function runSelfCheck() {
    // --- Parsing ---
    // Plain JSON still parses normally...
    assertEqual(parseJson('{"a":1}'), { a: 1 }, "plain JSON");
    // A "#" comment on its own line is stripped...
    assertEqual(parseJson('{\n  "a": 1 # a comment\n}'), { a: 1 }, "line comment");
    // A "#" inside a string (a hex colour) survives untouched...
    assertEqual(parseJson('{"color":"#ff0000"}'), { color: "#ff0000" }, "hex colour string");
    // A trailing comma before "}" is dropped...
    assertEqual(parseJson('{"a":1,}'), { a: 1 }, "trailing comma before }");
    // A trailing comma before "]" is dropped...
    assertEqual(parseJson("[1,2,]"), [1, 2], "trailing comma before ]");

    // --- Error line ---
    // Valid text (comments and trailing commas included) has no bad line...
    assertEqual(errorLine('{\n  "a": [1, 2,], # note\n}'), 0, "valid dialect");
    // A stray word is found on its own line...
    assertEqual(errorLine('{\n  "a": 1,\n  "b": [a, 1]\n}'), 3, "bad token");
    // Comment lines before the error don't shift the count...
    assertEqual(errorLine('# one\n# two\n{\n  "a": nope\n}'), 4, "after comments");
    // A missing comma shows up where the next item starts...
    assertEqual(errorLine('{\n  "a": 1\n  "b": 2\n}'), 3, "missing comma");
    // An unclosed brace runs to the end of the text...
    assertEqual(errorLine('{\n  "a": 1,\n  "b": 2\n'), 4, "unclosed brace");
    // A "#" inside a string is text, not a comment...
    assertEqual(errorLine('{\n  "c": "#fff",\n  "d": x\n}'), 3, "hash in string");
    // A comma inside a string is left alone, not treated as trailing...
    assertEqual(parseJson('{"a":"x,"}'), { a: "x," }, "comma inside string");

    // --- Validation ---
    const noLoadFile = () => { throw new Error("loadFile should not have been called"); };

    // An object fills in defaults for whatever the raw data omits...
    const objectSchema = {
        type: "object",
        fields: {
            radius: { type: "number", default: 16, min: 0 },
            accent: { type: "color", default: "#87af5f" }
        }
    };
    assertEqual(validate(objectSchema, { radius: 12 }, "", noLoadFile),
        { radius: 12, accent: "#87af5f" }, "object fills in a missing field's default");
    // A whole object left out is built from its fields' defaults, quietly...
    let warnings = captureWarnings(() => {
        assertEqual(validate(objectSchema, undefined, "theme", noLoadFile),
            { radius: 16, accent: "#87af5f" }, "missing object built from defaults");
    });
    if (warnings.length !== 0) throw new Error("a missing object should not warn");

    // A null object (a stray null in a list) is built from defaults, with a warning...
    warnings = captureWarnings(() => {
        assertEqual(validate(objectSchema, null, "modules[0]", noLoadFile),
            { radius: 16, accent: "#87af5f" }, "null object built from defaults");
    });
    if (warnings.length !== 1) throw new Error("a null object should warn once");

    // A number below its minimum is clamped, with a warning...
    warnings = captureWarnings(() => {
        const result = validate({ type: "number", default: 0, min: 0 }, -5, "radius", noLoadFile);
        assertEqual(result, 0, "number clamps to its minimum");
    });
    if (warnings.length !== 1) throw new Error("expected exactly one warning for a clamped number");

    // A number of the wrong type falls back to its default...
    captureWarnings(() => {
        assertEqual(validate({ type: "number", default: 16 }, "twelve", "radius", noLoadFile),
            16, "wrong-typed number falls back to default");
    });

    // A color present as a string passes straight through...
    assertEqual(validate({ type: "color", default: "#000000" }, "#ff0000", "accent", noLoadFile),
        "#ff0000", "color string passes through");

    // A string passes through; a non-string falls back to its default...
    assertEqual(validate({ type: "string", default: "" }, "DP-1", "screen", noLoadFile),
        "DP-1", "string passes through");
    captureWarnings(() => {
        assertEqual(validate({ type: "string", default: "" }, 3, "screen", noLoadFile),
            "", "non-string falls back to default");
    });

    // A choice accepts a listed value...
    const choiceSchema = { type: "choice", values: ["top", "bottom"], default: "bottom" };
    assertEqual(validate(choiceSchema, "top", "edge", noLoadFile),
        "top", "choice accepts a listed value");
    // ...and falls back, with one warning, for anything unlisted...
    warnings = captureWarnings(() => {
        assertEqual(validate(choiceSchema, "middle", "edge", noLoadFile),
            "bottom", "choice falls back on an unlisted value");
    });
    if (warnings.length !== 1) throw new Error("expected exactly one warning for an unlisted choice");

    // A bool accepts true/false, and the text "true"/"false" too...
    const boolSchema = { type: "bool", default: true };
    assertEqual(validate(boolSchema, true, "flag", noLoadFile), true, "bool true");
    assertEqual(validate(boolSchema, "false", "flag", noLoadFile), false, "bool from text");
    // ...anything else falls back, with one warning...
    warnings = captureWarnings(() => {
        assertEqual(validate(boolSchema, 3, "flag", noLoadFile), true, "bool falls back");
    });
    if (warnings.length !== 1) throw new Error("expected exactly one warning for a bad bool");

    // A list validates each of its entries against the one entry schema...
    const listSchema = { type: "list", entry: { type: "number", default: 0, min: 0 } };
    assertEqual(validate(listSchema, [1, 2, 3], "sizes", noLoadFile),
        [1, 2, 3], "list validates every entry");

    // A list still works against an array-like object that isn't a real
    // Array — the lore.md L8 case...
    const arrayLike = { length: 2, 0: 5, 1: 6, map: Array.prototype.map };
    assertEqual(validate(listSchema, arrayLike, "sizes", noLoadFile),
        [5, 6], "list accepts a duck-typed array-like value");

    // A map keeps every name, in order, and checks each value against
    // the one entry schema...
    const mapSchema = { type: "map", entry: objectSchema, default: {} };
    assertEqual(validate(mapSchema, { b: { radius: 1 }, a: {} }, "sizes", noLoadFile),
        { b: { radius: 1, accent: "#87af5f" }, a: { radius: 16, accent: "#87af5f" } },
        "map validates every named entry, in order");
    // A map left out uses its default, quietly...
    assertEqual(validate(mapSchema, undefined, "sizes", noLoadFile), {}, "missing map uses default");
    // A list where a map belongs is refused with one warning...
    warnings = captureWarnings(() => {
        assertEqual(validate(mapSchema, [1, 2], "sizes", noLoadFile), {}, "list instead of map → {}");
    });
    if (warnings.length !== 1) throw new Error("a list instead of a map should warn once");

    // --- Merge ---
    // An override changes one nested key and keeps its siblings...
    const base = { a: 1, frame: { inset: 2, width: 1 }, list: [1, 2] };
    const over = { frame: { width: 3 }, list: [9] };
    assertEqual(merge(base, over), { a: 1, frame: { inset: 2, width: 3 }, list: [9] },
        "merge: nested key overrides, siblings kept, list replaced");
    // Nothing on top: a copy of the base...
    assertEqual(merge(base, undefined), base, "merge: no override → base");
    // Neither input is touched...
    assertEqual(base, { a: 1, frame: { inset: 2, width: 1 }, list: [1, 2] }, "merge: base untouched");
    assertEqual(over, { frame: { width: 3 }, list: [9] }, "merge: override untouched");
    // An object over a plain value (or the other way) replaces it...
    assertEqual(merge({ a: 1 }, { a: { b: 2 } }), { a: { b: 2 } }, "merge: object replaces value");

    // Opaque hands back inline data completely unchanged...
    assertEqual(validate({ type: "opaque", default: [] }, { anything: "goes" }, "instances", noLoadFile),
        { anything: "goes" }, "opaque passes inline data through untouched");

    // Opaque follows a string reference through the supplied loadFile...
    const fakeLoadFile = name => (name === "instances.json" ? [{ id: "nino1" }] : undefined);
    assertEqual(validate({ type: "opaque", default: [] }, "instances.json", "instances", fakeLoadFile),
        [{ id: "nino1" }], "opaque follows a split-file reference");

    // A traversal attempt is refused — loadFile is never even called...
    warnings = captureWarnings(() => {
        const result = validate({ type: "opaque", default: "safe" }, "../secrets.json", "instances", noLoadFile);
        assertEqual(result, "safe", "traversal attempt falls back to default");
    });
    if (warnings.length !== 1) throw new Error("expected exactly one warning for a traversal attempt");
    console.log("ConfigTools self-check passed");
}

// Only runs the self-check when this file is executed directly via node
// (`require` does not exist in QML at all)...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
