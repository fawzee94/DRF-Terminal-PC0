// Services: which module services must run, from who uses them. Pure
// functions — ModuleServices.qml does the creating and destroying.
//
// A user is a shown view, an open card or a desktop entry: { module, uses,
// services } (`uses` the names it asks for, `services` its module's
// name → file), maybe `options`, `desktop: true` and `serviceUses` (each
// of its module's services → the names that service itself uses).
// A service's key is "<module>/<name>", or "nino/<name>" for one of
// Nino's own (the `reserved` names, e.g. ["cursor"]).

// How many users each service has, over every owner's users. `owners` =
// { <owner>: [users] }...
function counts(owners, reserved) {
    const total = {};
    for (const owner of Object.keys(owners))
        for (const user of owners[owner])
            for (const k of keysOf(user, reserved).keys)
                // Another module's service is only borrowed: its own users start it...
                if (!k.cross) total[k.key] = (total[k.key] || 0) + 1;
    return total;
}

// What starts (no users before, some now) and stops (some before, none now)...
function diff(before, after) {
    return {
        start: Object.keys(after).filter(k => !(before[k] > 0)),
        stop: Object.keys(before).filter(k => !(after[k] > 0))
    };
}

// What a user is handed: { <name>: the running object, or null }...
function servicesFor(user, running, reserved) {
    const handed = {};
    for (const k of keysOf(user, reserved).keys)
        handed[k.name] = running.hasOwnProperty(k.key) ? running[k.key] : null;
    return handed;
}

// The options a service is made with: a desktop user's (the config's
// "desktop" list) win, else the first user's that has any, else none...
function optionsFor(key, owners, reserved) {
    const asking = [];
    for (const owner of Object.keys(owners))
        for (const user of owners[owner])
            if (user.options && keysOf(user, reserved).keys.some(k => k.key === key)) asking.push(user);
    const desktop = asking.filter(user => user.desktop === true);
    const chosen = desktop.length > 0 ? desktop[0] : asking[0];
    return chosen ? chosen.options : {};
}

// What a module service itself uses (its module.json "uses"), read from
// any user of its module — they all carry the same manifest...
function serviceUsesFor(key, owners) {
    const slash = key.indexOf("/");
    const module = key.slice(0, slash);
    const name = key.slice(slash + 1);
    for (const owner of Object.keys(owners))
        for (const user of owners[owner])
            if (user.module === module && user.serviceUses && user.serviceUses[name]) return user.serviceUses[name];
    return [];
}

// The services a user asks for, as keys, and warnings for names that are
// neither the module's nor Nino's, or module services named like Nino's.
// "<module>/<service>" names another module's service (cross: true)...
function keysOf(user, reserved) {
    const keys = [];
    const warnings = [];
    for (const name of user.uses) {
        if (name.indexOf("/") > 0) {
            // "<module>/<service>": another module's service, by its key...
            keys.push({ key: name, name: name, module: name.slice(0, name.indexOf("/")), file: "", cross: true });
        } else if (reserved.indexOf(name) !== -1) {
            if (user.services.hasOwnProperty(name))
                warnings.push(`${user.module}: "${name}" is Nino's, the module's own is ignored`);
            keys.push({ key: "nino/" + name, name: name, module: "nino", file: "" });
        } else if (user.services.hasOwnProperty(name)) {
            keys.push({ key: user.module + "/" + name, name: name, module: user.module, file: user.services[name] });
        } else {
            warnings.push(`${user.module}: "${name}" isn't a service of ${user.module} or Nino`);
        }
    }
    return { keys: keys, warnings: warnings };
}

function runSelfCheck() {
    const tags = { module: "mango", uses: ["tags"], services: { tags: "Tags.qml" } };
    // Keys: a module's own service, a reserved one of Nino's...
    assertEqual(keysOf(tags, ["cursor"]).keys, [{ key: "mango/tags", name: "tags", module: "mango", file: "Tags.qml" }],
        "a module key");
    assertEqual(keysOf({ module: "m", uses: ["cursor"], services: {} }, ["cursor"]).keys,
        [{ key: "nino/cursor", name: "cursor", module: "nino", file: "" }], "a reserved key");
    // An unknown name: no key, one warning; the module's own "cursor" loses to Nino's, warned...
    const unknown = keysOf({ module: "m", uses: ["nope"], services: {} }, ["cursor"]);
    assertEqual([unknown.keys, unknown.warnings.length], [[], 1], "unknown name");
    const clash = keysOf({ module: "m", uses: ["cursor"], services: { cursor: "C.qml" } }, ["cursor"]);
    assertEqual([clash.keys[0].key, clash.warnings.length], ["nino/cursor", 1], "a module can't take a reserved name");
    // Counts sum every owner's users...
    const owners = Object.freeze({ host1: [tags], host2: [tags, { module: "m", uses: ["cursor"], services: {} }] });
    assertEqual(counts(owners, ["cursor"]), { "mango/tags": 2, "nino/cursor": 1 }, "counts");
    // Diff: what starts (0 → some) and stops (some → 0)...
    assertEqual(diff({ "a/x": 1 }, { "a/x": 2, "a/y": 1 }), { start: ["a/y"], stop: [] }, "start");
    assertEqual(diff({ "a/x": 1 }, {}), { start: [], stop: ["a/x"] }, "stop");
    // A state switch: the old users replaced by new ones still using a/x → nothing stops...
    const before = counts({ host: [{ module: "a", uses: ["x"], services: { x: "X.qml" } }] }, []);
    const after = counts({ host: [{ module: "a", uses: ["x"], services: { x: "X.qml" } }, { module: "b", uses: [], services: {} }] }, []);
    assertEqual(diff(before, after), { start: [], stop: [] }, "a switch keeps a shared service");
    // A reserved service starts like any other (the caller requests it)...
    assertEqual(diff({}, { "nino/cursor": 1 }), { start: ["nino/cursor"], stop: [] }, "reserved starts");
    // What a user is handed: running objects, null for one not running...
    const running = { "mango/tags": "TAGS", "nino/cursor": "CURSOR" };
    assertEqual(servicesFor({ module: "mango", uses: ["tags", "cursor"], services: { tags: "Tags.qml" } }, running, ["cursor"]),
        { tags: "TAGS", cursor: "CURSOR" }, "services for a user");
    assertEqual(servicesFor({ module: "a", uses: ["x"], services: { x: "X.qml" } }, {}, []), { x: null }, "not running → null");
    // Options: a desktop user's win, else the first user's, else none...
    const viewUser = { module: "w", uses: ["s"], services: { s: "S.qml" }, options: { a: 2 } };
    const deskUser = { module: "w", uses: ["s"], services: { s: "S.qml" }, options: { a: 1 }, desktop: true };
    assertEqual(optionsFor("w/s", { host: [viewUser], desk: [deskUser] }, []), { a: 1 }, "desktop options win");
    assertEqual(optionsFor("w/s", { host: [viewUser] }, []), { a: 2 }, "first user's options");
    assertEqual(optionsFor("w/s", { host: [{ module: "w", uses: ["s"], services: { s: "S.qml" } }] }, []), {}, "no options → {}");
    assertEqual(optionsFor("w/s", {}, []), {}, "no users → {}");
    // A desktop user counts like any user...
    assertEqual(counts({ host: [viewUser], desk: [deskUser] }, []), { "w/s": 2 }, "desktop user counted");
    // Another module's service ("<module>/<service>"): a key of its own,
    // never counted (only its own users start it), handed when running...
    const idle = { module: "idle", uses: ["wallpaper/wallpaper"], services: {} };
    assertEqual(keysOf(idle, ["cursor"]), { keys: [{ key: "wallpaper/wallpaper", name: "wallpaper/wallpaper", module: "wallpaper", file: "", cross: true }], warnings: [] },
        "a cross-module key");
    assertEqual(counts({ desk: [idle] }, ["cursor"]), {}, "a cross-module use isn't counted");
    assertEqual(servicesFor(idle, { "wallpaper/wallpaper": "WP" }, []), { "wallpaper/wallpaper": "WP" }, "cross handed when running");
    assertEqual(servicesFor(idle, {}, []), { "wallpaper/wallpaper": null }, "cross not running → null");
    // What a running module service itself uses (its module.json entry's
    // "uses"), from any user of that module...
    const owners2 = { desk: [{ module: "idle", uses: ["idle"], services: { idle: "S.qml" }, serviceUses: { idle: ["wallpaper/wallpaper"] } }] };
    assertEqual(serviceUsesFor("idle/idle", owners2), ["wallpaper/wallpaper"], "a service's own uses");
    assertEqual(serviceUsesFor("idle/other", owners2), [], "no uses declared → []");
    assertEqual(serviceUsesFor("nope/x", owners2), [], "no user of the module → []");
    console.log("Services self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Services self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
