pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/ConfigTools.js" as ConfigTools

// The one place config.json gets read, parsed and validated. No file
// watching on purpose — a re-read only happens when reload() is called
// (wired to IPC later), never automatically from a filesystem event. See
// docs/code_rules.md "Project parts" (config) and docs/open_items.md.
Singleton {
    id: root

    // The validated, defaulted result everything else reads...
    property var data: ({})
    // What the last read found wrong, one line each ([] = all fine). A
    // new list on every read, so every read notifies...
    property var problems: []
    // The where-Nino-sits switches a state may force...
    readonly property var switchFields: ["target", "screen", "contact"]
    // A reload() is waiting for its read to finish...
    property bool reloading: false

    // The first read, synchronous (blockLoading), before anything reads
    // `data` — the file's own `loaded` only comes later...
    Component.onCompleted: updateData()

    // Parsed once from schema.json. A plain binding, so reading it forces
    // a synchronous read the first time anything touches it (lore.md
    // L32)...
    readonly property var schema: ConfigTools.parseJson(schemaFile.text())

    FileView {
        id: schemaFile
        path: Quickshell.shellPath("config/schema.json")
        blockLoading: true
    }

    FileView {
        id: configFile
        path: Quickshell.shellPath("config/config.json")
        blockLoading: true
        // A reload()'s read finished — rebuild `data`, even if the text is
        // unchanged. reload() returns before the new text is in (lore.md
        // L33); by `loaded` it is. The startup read's late `loaded` is
        // skipped (Component.onCompleted already built `data`)...
        onLoaded: {
            if (!root.reloading) return;
            root.reloading = false;
            root.updateData();
        }
    }

    // A split file is opened just long enough for one read, then thrown
    // away — nothing here keeps a FileView alive per reference...
    Component {
        id: splitFile
        FileView { blockLoading: true }
    }

    // Builds `data` from configFile's text (at startup, or from its
    // `loaded` — never straight after reload(), lore.md L33)...
    function updateData() {
        // Parse the text that's there right now...
        const text = configFile.text();
        let parsed;
        try {
            parsed = ConfigTools.parseJson(text);
        } catch (e) {
            // Keep whatever `data` already held — a bad edit should not
            // blank out a config that was working a moment ago...
            report([parseProblem("config.json", text) + " — keeping previous config"]);
            return;
        }
        // Validate it against the schema, handing the validator a way to
        // follow a split-file reference if it meets one. Its warnings
        // (values swapped for defaults) are collected, not just logged...
        let validated;
        const found = ConfigTools.captureWarnings(() => {
            validated = ConfigTools.validate(schema, withDefaults(parsed), "", loadFile);
        });
        // No states means no Nino: refuse it, keep what was there (at
        // startup that's nothing, and the shell exits)...
        if (Object.keys(validated.states).length === 0) {
            report(found.concat(["config has no states — keeping previous config"]));
            return;
        }
        // Plus the where-Nino-sits switches: shared values and per-state forced ones...
        data = Object.assign({}, validated, {
            sharedSwitches: sharedSwitches(parsed.stateDefaults),
            forcedSwitches: forcedSwitches(parsed.states, validated.states)
        });
        report(found);
    }

    // Logs each problem and publishes them as the new list...
    function report(found) {
        // Without ConfigTools' "[ConfigTools] " tag: these are the user's...
        const plain = found.map(message => message.replace(/^\[\w+\] /, ""));
        for (const message of plain) console.warn("[ConfigLoader] " + message);
        problems = plain;
    }

    // "<file> line N: not valid JSON" (no line if the finder sees none);
    // an empty text is a file that's missing or blank...
    function parseProblem(fileName, text) {
        if (text.trim() === "") return `${fileName}: missing or empty`;
        const line = ConfigTools.errorLine(text);
        return line > 0 ? `${fileName} line ${line}: not valid JSON` : `${fileName}: not valid JSON`;
    }

    // A copy of the parsed config where every state is stateDefaults with
    // the state's own fields on top (the parsed config is left as it was)...
    function withDefaults(parsed) {
        const states = parsed.states;
        if (typeof states !== "object" || states === null) return parsed;
        const filled = {};
        for (const name of Object.keys(states)) filled[name] = withAnchorAll(ConfigTools.merge(parsed.stateDefaults || {}, states[name]));
        return Object.assign({}, parsed, { states: filled });
    }

    // A state whose anchor monitors are each filled from "all" (and an
    // empty "all" added if missing), before validation — so the schema's
    // defaults only fill what neither sets. New objects; input untouched...
    function withAnchorAll(state) {
        const anchor = state && state.anchor;
        if (typeof anchor !== "object" || anchor === null || Array.isArray(anchor)) return state;
        const all = anchor.all || {};
        const filled = { all: all };
        for (const monitor of Object.keys(anchor)) if (monitor !== "all") filled[monitor] = ConfigTools.merge(all, anchor[monitor]);
        return Object.assign({}, state, { anchor: filled });
    }

    // The three switches every state doesn't set itself shares: from
    // stateDefaults, checked against the state schema. Its warnings are
    // dropped — the states it fills already reported them...
    function sharedSwitches(defaults) {
        const fields = schema.fields.states.entry.fields;
        const raw = defaults || {};
        const shared = {};
        ConfigTools.captureWarnings(() => {
            for (const field of switchFields) shared[field] = ConfigTools.validate(fields[field], raw[field], field);
        });
        return shared;
    }

    // Per state, the switches its own block sets, with their checked
    // values: { mini: { target: "cursor" }, ... }...
    function forcedSwitches(rawStates, validStates) {
        const forced = {};
        for (const name of Object.keys(validStates)) {
            const own = rawStates[name];
            forced[name] = {};
            // ponytail: a state given as a split-file name forces nothing; read the file if that's ever needed
            if (typeof own !== "object" || own === null) continue;
            for (const field of switchFields)
                if (field in own) forced[name][field] = validStates[name][field];
        }
        return forced;
    }

    // The public trigger — called by IPC, and only by IPC...
    function reload() {
        reloading = true;
        configFile.reload();
    }

    // Reads one referenced file and parses it. Returns undefined on any
    // failure, which leaves the validator to fall back to that field's
    // own default rather than taking the whole tree down with it...
    function loadFile(relativePath, path) {
        // A short-lived FileView, created just for this one read...
        const view = splitFile.createObject(root, { path: Quickshell.shellPath("config/" + relativePath) });
        const text = view.text();
        try {
            return ConfigTools.parseJson(text);
        } catch (e) {
            // validate() calls this inside updateData's capture, so the
            // warning joins the problems list...
            ConfigTools.warn(`${parseProblem(relativePath, text)} (at ${path})`);
            return undefined;
        } finally {
            // Thrown away either way — nothing keeps this one around...
            view.destroy();
        }
    }
}
