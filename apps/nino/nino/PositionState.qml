import QtQuick
import Quickshell
import "../config"
import "../lib"
import "../lib/ScreenSpace.js" as ScreenSpace
import "../lib/FollowMath.js" as FollowMath
import "../lib/Cycle.js" as Cycle
import "Placement.js" as Placement

// Where Nino sits, from three independent switches — target (anchor /
// free / cursor), screen (fixed / cursor) and contact (avoid / interact).
// Holds the state those need (the anchor, the free home, the fixed
// monitor), asks Placement.js where Nino belongs whenever anything
// changes, and moves the surface there. Owns the cursor service, so
// nothing polls the compositor unless a switch needs the cursor.
QtObject {
    id: root

    // The multi-screen surface showing Nino — moved only via its
    // moveTo()/glideTo(), and its item read for Nino's size...
    required property var surface

    // The three switches in force (Placement.switchesNow): the shown
    // state's forced ones, else the shared ones. Changed only through
    // setTarget / setScreen / setContact, a summon, a state switch or a
    // reload...
    readonly property string target: switches.target
    readonly property string screen: switches.screen
    readonly property string contact: switches.contact
    // The two layers: shared (from stateDefaults, IPC changes it) and this
    // visit's changes to fields the state forces, tagged with the state
    // they were made in. Reset by a reload...
    property var layers: ({ shared: ConfigLoader.data.sharedSwitches, visit: {}, visitState: "" })
    // The shown state (handed in: Body's shownState)...
    property string stateName: ""
    // Read straight from stateName, not through in-between properties: on a
    // state switch those can still hold the old state's values for a moment,
    // and Nino would glide toward them...
    readonly property var switches: Placement.switchesNow(layers.shared, forcedHere(),
        layers.visitState === stateName ? layers.visit : {})
    // The shown state's settings (anchor, cursorDistance), from Nino's body...
    readonly property var stateConfig: surface.item.stateConfig
    // The spots reanchor drops picked, per monitor name — kept across state
    // switches, cleared by a reload. Placement.anchorFor decides when one counts...
    property var reanchored: ({})
    // Where you left Nino (target free), and the monitor it was on...
    property var home: null
    property var homeScreen: null
    // The monitor Nino lives on while screen is fixed — startupScreen at
    // first, then wherever Nino is dropped or switched to fixed...
    property var fixedScreen: Quickshell.screens[0]
    // Their names, kept: a monitor gone (unplugged, or all of them around a
    // suspend) reads as null; the name finds it again when it's back...
    // (plain values, set only from live screens: a binding would blank them)...
    property string fixedScreenName: ""
    property string homeScreenName: ""
    // Nino has been put in its first spot (launch waits for this)...
    property bool placed: false

    // Cursor position, polled from the compositor (lore.md L27) — only
    // while a switch needs it...
    readonly property bool needsCursor: target === "cursor" || screen === "cursor" || contact === "avoid"
    // Hidden: nothing to place, so no polling (handed in: Cues' hidden)...
    property bool paused: false
    property CursorService cursor: CursorService {
        pollIntervalMs: ConfigLoader.data.cursorPollIntervalMs
    }
    // Whether this currently holds the cursor service on (never twice)...
    property bool holding: false
    // A reading has arrived since polling (re)started — the service keeps
    // its last reading while stopped, which may be long out of date...
    property bool fresh: false
    // The cursor, or null until a fresh reading is in. Only while polling:
    // a reading already on its way when polling stops still lands, and
    // would sit here as "fresh" long after the cursor moved...
    readonly property var freshCursor: fresh && holding ? cursor.lastReading : null
    // A summon waiting for its one cursor reading (polling was off)...
    property bool summonPending: false

    // A switch changed: go where it says. Free with no home yet (a state
    // switch can get here before any IPC did) makes here the home...
    onTargetChanged: {
        if (target === "free" && home === null) makeHome();
        update("switch");
    }
    onScreenChanged: update("switch")
    onContactChanged: update("switch")
    // Leaving a state drops its visit changes...
    onStateNameChanged: layers = { shared: layers.shared, visit: {}, visitState: "" }
    onNeedsCursorChanged: syncPolling()
    // Shown again: placed afresh, so the first new reading puts Nino
    // straight at the cursor (a jump, like the launch) instead of a glide
    // from where it hid...
    onPausedChanged: {
        syncPolling();
        if (paused) return;
        if (needsCursor) placed = false;
        update("show");
    }
    onFixedScreenChanged: if (fixedScreen) fixedScreenName = fixedScreen.name
    onHomeScreenChanged: if (homeScreen) homeScreenName = homeScreen.name
    // Monitors removed or added: gone screens are swapped for the ones with
    // their names (else the first), then the spot is worked out again.
    // Nothing while no monitor exists at all (mid-suspend)...
    property Connections screensWatch: Connections {
        target: Quickshell
        function onScreensChanged() {
            if (Quickshell.screens.length === 0) return;
            root.fixedScreen = ScreenSpace.stillThere(Quickshell.screens, root.fixedScreen, root.fixedScreenName);
            if (root.homeScreen !== null || root.homeScreenName !== "")
                root.homeScreen = ScreenSpace.stillThere(Quickshell.screens, root.homeScreen, root.homeScreenName);
            root.update("screens");
        }
    }
    // Changed-handlers don't fire for starting values, so start here...
    Component.onCompleted: {
        fixedScreen = screenNamed(ConfigLoader.data.startupScreen);
        syncPolling();
        update("start");
    }

    // Every fresh cursor reading is a chance to move — but only one Nino
    // asked for: the cursor is shared, and a module using it keeps it
    // polling when Nino itself doesn't need it...
    property Connections readings: Connections {
        target: root.cursor
        function onLastReadingChanged() {
            if (!root.holding && !root.summonPending) return;
            root.fresh = true;
            if (root.summonPending) root.summonWithReading();
            root.update("cursor");
        }
    }

    // Nino's size changing (a morph, every frame) moves it at once, and so
    // does a new state (its anchor or distance may differ, same size or not)...
    property Connections sizeWatch: Connections {
        target: root.surface.item
        function onWidthChanged() { root.update("size"); }
        function onHeightChanged() { root.update("size"); }
        function onStateConfigChanged() { root.update("size"); }
    }

    // A config reload drops any re-anchor, back to the states' own, and
    // any switch changes, back to config's...
    property Connections configWatch: Connections {
        target: ConfigLoader
        function onDataChanged() {
            root.reanchored = {};
            root.layers = { shared: ConfigLoader.data.sharedSwitches, visit: {}, visitState: "" };
            root.update("reload");
        }
    }

    // Ask where Nino belongs and move it there. Never mid-drag (the hand is
    // moving it). The first placement jumps — waiting for a cursor reading
    // if a switch needs one. A size change jumps too (a glide would lag
    // behind a morph and hang off an edge) — unless Nino is gliding over
    // to another monitor, then that glide is re-aimed...
    function update(cause) {
        // Hidden: placed when shown (update "show")...
        if (surface.dragging || paused) return;
        if (!placed && needsCursor && !freshCursor) return;
        const spot = Placement.spotFor(placementState(), placementWorld(),
                                       { ScreenSpace: ScreenSpace, FollowMath: FollowMath });
        if (!placed) {
            surface.moveTo(spot.x, spot.y);
            placed = true;
            return;
        }
        // Already there, or already heading there: nothing to do...
        const heading = surface.destination();
        if (spot.x === heading.x && spot.y === heading.y) return;
        if (cause === "size" && (!surface.gliding || spot.screen === surface.screen)) surface.moveTo(spot.x, spot.y);
        else surface.glideTo(spot.x, spot.y);
    }

    // A drag just ended (only possible with contact interact). Free: the
    // drop is the new home. Anchor: the drop monitor's own rule — snap
    // back, or re-anchor to the nearest spot there (kept for that monitor).
    // Dropped on another monitor: that one becomes the fixed one — except
    // a snapBack, which goes home...
    function dropped() {
        const here = stateConfig.anchor[surface.screen.name] || stateConfig.anchor.all;
        const snapBack = target === "anchor" && here.drop === "snapBack";
        if (!snapBack) fixedScreen = surface.screen;
        if (target === "free") makeHome();
        if (target === "anchor" && here.drop === "reanchor") keepDrop(surface.screen.name, nearestAnchorToNino(here));
        update("drop");
    }

    // A new reanchored map with this monitor's spot set (never edit the old one)...
    function keepDrop(monitorName, spot) {
        const next = Object.assign({}, reanchored);
        next[monitorName] = spot;
        reanchored = next;
    }

    // Switch target, screen or contact by name, refusing anything config
    // wouldn't accept. Switching to free makes here the home, switching to
    // fixed makes this monitor the fixed one (not on a state switch: those
    // keep the old ones)...
    function setTarget(name) {
        if (!allowed("target", name)) return;
        if (name === "free" && target !== "free") makeHome();
        put("target", name);
    }
    function setScreen(name) {
        if (!allowed("screen", name)) return;
        if (name === "fixed" && screen !== "fixed") fixedScreen = surface.screen;
        put("screen", name);
    }
    function setContact(name) {
        if (allowed("contact", name)) put("contact", name);
    }

    // Set one switch in the right layer (Placement.setSwitch)...
    function put(field, value) {
        const visit = layers.visitState === stateName ? layers.visit : {};
        const next = Placement.setSwitch({ shared: layers.shared, visit: visit }, forcedHere(), field, value);
        layers = { shared: next.shared, visit: next.visit, visitState: stateName };
    }

    // The switches the shown state forces...
    function forcedHere() {
        return ConfigLoader.data.forcedSwitches[stateName] || {};
    }

    // Call Nino under the cursor (see Placement.summoned). Polling off:
    // ask for one reading and finish when it comes. Never mid-drag...
    function summon() {
        if (surface.dragging) return;
        if (freshCursor) {
            finishSummon(freshCursor);
            return;
        }
        if (summonPending) return;
        summonPending = true;
        cursor.request();
    }

    // The awaited reading arrived: hand the poller back, then summon...
    function summonWithReading() {
        summonPending = false;
        cursor.release();
        finishSummon(cursor.lastReading);
    }

    // Switches first — their change handlers move Nino — then
    // the summon's home and monitor, then the glide, which wins...
    function finishSummon(p) {
        const monitor = ScreenSpace.screenAt(Quickshell.screens, p.x, p.y);
        if (!monitor) return;
        const next = Placement.summoned(placementState(), p, monitor);
        put("target", next.target);
        put("contact", next.contact);
        home = next.home;
        homeScreen = next.homeScreen;
        fixedScreen = next.fixedScreen;
        surface.glideTo(p.x, p.y);
    }

    // Step to the next target in config's targetCycle...
    function cycleTarget() {
        const name = Cycle.step(ConfigLoader.data.targetCycle, target, ConfigLoader.schema.fields.states.entry.fields.target.values, "targetCycle");
        if (name !== "") setTarget(name);
    }

    // Flip between the two screens / the two contacts...
    function toggleScreen() {
        setScreen(screen === "fixed" ? "cursor" : "fixed");
    }
    function toggleContact() {
        setContact(contact === "avoid" ? "interact" : "avoid");
    }

    // Is this one of the field's values? Warns with the list if not. The
    // allowed names live in schema.json, one source of truth...
    function allowed(field, name) {
        const values = ConfigLoader.schema.fields.states.entry.fields[field].values;
        if (values.indexOf(name) !== -1) return true;
        console.warn(`[PositionState] "${name}" is not a ${field}: ${values.join(" | ")}`);
        return false;
    }

    // Everything Placement needs to know about Nino's settings...
    function placementState() {
        return {
            target: target, screen: screen, contact: contact,
            anchors: stateConfig.anchor, reanchored: reanchored,
            home: home, homeScreen: homeScreen, fixedScreen: fixedScreen,
            cursorDistance: stateConfig.cursorDistance
        };
    }

    // ...and about the world right now...
    function placementWorld() {
        return {
            cursor: freshCursor,
            centre: surface.destination(),
            size: { width: surface.item.width, height: surface.item.height },
            screens: Quickshell.screens
        };
    }

    // Home = where Nino is heading, on the monitor that holds it...
    function makeHome() {
        home = surface.destination();
        homeScreen = ScreenSpace.screenAt(Quickshell.screens, home.x, home.y) || surface.screen;
    }

    // The anchor spot closest to Nino's current point, on its current
    // screen, keeping that screen's anchor margin and drop setting...
    function nearestAnchorToNino(anchor) {
        const spot = ScreenSpace.nearestAnchor(surface.screen,
            { x: surface.globalX, y: surface.globalY },
            { width: surface.item.width, height: surface.item.height }, anchor.margin);
        return { edge: spot.edge, alignment: spot.alignment, margin: anchor.margin, drop: anchor.drop };
    }

    // Hold the cursor service exactly while needed and shown — never
    // twice. Worked out here, not read from a binding: inside a change
    // handler a binding can still hold its old value (lore.md L46)...
    function syncPolling() {
        const wanted = needsCursor && !paused;
        if (wanted === holding) return;
        holding = wanted;
        fresh = false;
        if (wanted) cursor.request();
        else cursor.release();
    }

    // Find a monitor by name; empty or unknown falls back to the first one...
    function screenNamed(name) {
        const match = ScreenSpace.screenNamed(Quickshell.screens, name);
        if (match) return match;
        // Empty name is the documented "first screen"; anything else is a typo...
        if (name !== "") console.warn(`[PositionState] no screen named "${name}", using the first one`);
        return Quickshell.screens[0];
    }
}
