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
        let parsed;
        try {
            parsed = ConfigTools.parseJson(configFile.text());
        } catch (e) {
            // Keep whatever `data` already held — a bad edit should not
            // blank out a config that was working a moment ago...
            console.warn("[ConfigLoader] config.json is not valid JSON — keeping previous config: " + e.message);
            return;
        }
        // Validate it against the schema, handing the validator a way to
        // follow a split-file reference if it meets one...
        const validated = ConfigTools.validate(schema, withDefaults(parsed), "", loadFile);
        // No states means no Nino: refuse it, keep what was there (at
        // startup that's nothing, and the shell exits)...
        if (Object.keys(validated.states).length === 0) {
            console.warn("[ConfigLoader] config has no states — keeping previous config");
            return;
        }
        data = validated;
    }

    // A copy of the parsed config where every state is stateDefaults with
    // the state's own fields on top (the parsed config is left as it was)...
    function withDefaults(parsed) {
        const states = parsed.states;
        if (typeof states !== "object" || states === null) return parsed;
        const filled = {};
        for (const name of Object.keys(states)) filled[name] = ConfigTools.merge(parsed.stateDefaults || {}, states[name]);
        return Object.assign({}, parsed, { states: filled });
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
        try {
            return ConfigTools.parseJson(view.text());
        } catch (e) {
            console.warn(`[ConfigLoader] could not read "${relativePath}" at ${path}: ${e.message}`);
            return undefined;
        } finally {
            // Thrown away either way — nothing keeps this one around...
            view.destroy();
        }
    }
}
