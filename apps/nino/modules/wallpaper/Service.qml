import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "Wallpaper.js" as Wallpaper

// The wallpaper service: one background window per screen (Backdrop),
// each showing its folder's wallpapers in turn. Owns the state (see
// Wallpaper.js), reads the folders, saves to wallpaper.json in
// Quickshell's state folder after every change. Views and the card call
// the functions below; with sync on, `name` only matters for setFit.
Scope {
    id: root

    // The module's options from config (Nino hands them in) — they only
    // seed what wallpaper.json doesn't have...
    property var options: ({})
    // All screens and their settings; reassigned, never edited...
    property var state: null
    // The crossfade length, live from config...
    readonly property int fadeMs: options && typeof options.fadeMs === "number" ? options.fadeMs : 800
    // The screen whose timer ticks for everyone while synced...
    readonly property string leadScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""
    readonly property var screenNames: Quickshell.screens.map(s => s.name)
    // Every folder some screen shows now, once each...
    readonly property var folders: state === null ? []
        : screenNames.map(n => Wallpaper.shownFor(state, n).folder).filter((f, i, all) => f !== "" && all.indexOf(f) === i)
    // False until every folder in use has been read once: screens show
    // nothing before, so a saved file deleted since is never tried...
    property bool checked: false
    // Folders already warned about (empty, missing, nothing playable)...
    property var warned: ({})

    function next(name) { move(name, "next"); }
    function previous(name) { move(name, "previous"); }
    function random(name) { move(name, "random"); }
    function setFolder(name, path) { change(name, { folder: path }); }
    function setEvery(name, text) { change(name, { every: text }); }
    function setOrder(name, order) { change(name, { order: order }); }
    function setFit(name, fit) { change(name, { fit: fit }); }
    function setSync(on, fromName) { update(Wallpaper.setSync(state, on, fromName)); }
    function togglePause() { update(Object.assign({}, state, { paused: !state.paused })); }
    // The file a screen shows now ("" none, or folders not read yet) —
    // for other modules (the lock screen)...
    function fileFor(name) { return state !== null && checked ? Wallpaper.shownFor(state, name).file : ""; }

    // One step for a screen (all of them while synced). Its folder still
    // loading → nothing yet...
    function move(name, how) {
        const shown = Wallpaper.shownFor(state, name);
        const files = filesIn(shown.folder);
        if (files === null) return;
        const moved = Wallpaper.step(shown, files, how, Math.random());
        update(Wallpaper.apply(state, name, { file: moved.file, history: moved.history }));
    }

    // A settings change, then whatever it makes the screen show...
    function change(name, changes) {
        update(Wallpaper.apply(state, name, changes));
    }

    // The one place the state changes: saved, then checked...
    function update(next) {
        state = next;
        stateFile.setText(JSON.stringify(state));
        settleSoon.restart();
    }

    // Every screen shows a file from its folder: one that's gone (deleted,
    // folder changed, first run) moves on to the next. An empty folder →
    // black, said once...
    function settle() {
        if (state === null) return;
        let loading = false;
        for (const name of state.sync ? [leadScreen] : screenNames) {
            const shown = Wallpaper.shownFor(state, name);
            const files = filesIn(shown.folder);
            if (files === null) {
                loading = true;
                continue;
            }
            if (files.length === 0) {
                warnOnce(shown.folder);
                if (shown.file !== "") update(Wallpaper.apply(state, name, { file: "" }));
            } else if (files.indexOf(shown.file) === -1) {
                move(name, "next");
            }
        }
        if (!loading) checked = true;
    }

    // A folder's playable files, in name order; null while it's loading.
    // Only paths inside the folder count: a folder that doesn't exist makes
    // FolderListModel list the working directory instead (lore.md L87)...
    function filesIn(folder) {
        if (folder === "") return [];
        for (let i = 0; i < listings.count; i++) {
            const listing = listings.objectAt(i);
            if (listing === null || listing.path !== folder) continue;
            if (listing.status !== FolderListModel.Ready) return null;
            const files = [];
            for (let row = 0; row < listing.count; row++) {
                const file = listing.get(row, "filePath");
                if (file.indexOf(folder + "/") === 0 && Wallpaper.isImage(file)) files.push(file);
            }
            return files;
        }
        return null;
    }

    function warnOnce(folder) {
        if (warned[folder]) return;
        warned = Object.assign({}, warned, { [folder]: true });
        console.warn(`[wallpaper] nothing to show in "${folder}" (empty, missing, or no images)`);
    }

    // A screen plugged in gets its saved settings back, or the options'...
    onScreenNamesChanged: if (state !== null) update(Wallpaper.restore(state, options, screenNames))

    Component.onCompleted: {
        let saved = null;
        try {
            saved = JSON.parse(stateFile.text());
        } catch (e) {
            saved = null;
        }
        update(Wallpaper.restore(saved, options, screenNames));
    }

    // Last run's state; missing or broken is fine (seeded from options)...
    FileView {
        id: stateFile
        path: Quickshell.statePath("wallpaper.json")
        blockLoading: true
        printErrors: false
    }

    // One listing per folder in use. Read when needed; a change in a folder
    // (a file deleted, added) is checked like any other change...
    Instantiator {
        id: listings
        model: root.folders
        delegate: FolderListModel {
            required property string modelData
            readonly property string path: modelData
            folder: "file://" + modelData
            showDirs: false
            caseSensitive: false
            sortField: FolderListModel.Name
            onStatusChanged: settleSoon.restart()
            onCountChanged: settleSoon.restart()
        }
    }

    // settle() after the current change is done. The service's own timer,
    // not Qt.callLater: it dies with the service (lore.md L85)...
    Timer {
        id: settleSoon
        interval: 0
        onTriggered: root.settle()
    }

    Variants {
        model: Quickshell.screens
        Backdrop { service: root }
    }
}
