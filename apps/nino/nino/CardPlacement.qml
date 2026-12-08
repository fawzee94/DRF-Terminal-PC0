import QtQuick
import Quickshell
import "../config"
import "../lib/ScreenSpace.js" as ScreenSpace
import "../lib/FollowMath.js" as FollowMath
import "Placement.js" as Placement

// Where a context card sits: parked (target free — where it was dropped,
// on that monitor) or following the cursor (target cursor, on the
// cursor's monitor). Never anchored. Contact is Nino's, handed in. Asks
// Placement.js, the same maths as Nino, and moves the card's surface.
// Borrows Nino's cursor reader, so a card adds no polling of its own.
QtObject {
    id: root

    // The card's surface — moved only via its moveTo()/glideTo()...
    required property var surface
    // Nino's cursor reader, shared: held (request) only while needed...
    required property var cursor
    // Nino's contact (avoid | interact), bound live...
    required property string contact
    // Parked ("free") or following ("cursor"). Starts parked...
    property string target: "free"
    // Following, the card lives on the cursor's monitor; parked, on its own...
    readonly property string screen: target === "cursor" ? "cursor" : "fixed"
    // Where the card was parked, its monitor, and the monitor it lives on...
    property var home: null
    property var homeScreen: null
    property var fixedScreen: Quickshell.screens[0]
    // Their names, kept: a monitor gone (unplugged, or all of them around a
    // suspend) reads as null; the name finds it again when it's back...
    // (plain values, set only from live screens: a binding would blank them)...
    property string fixedScreenName: ""
    property string homeScreenName: ""
    // The card has been put in its first spot (its launch waits for this)...
    property bool placed: false
    // Whether this card currently holds the cursor reader (never twice)...
    property bool holding: false
    // A reading has arrived since this card started holding the reader...
    property bool fresh: false
    // The cursor, or null until a fresh reading is in, while held...
    readonly property var freshCursor: fresh && holding ? cursor.lastReading : null
    // Following or avoiding needs the cursor...
    readonly property bool needsCursor: target === "cursor" || contact === "avoid"

    // A switch changed: go where it now says...
    onTargetChanged: update("switch")
    onContactChanged: update("switch")
    onNeedsCursorChanged: syncPolling()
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
    Component.onCompleted: {
        if (fixedScreen) fixedScreenName = fixedScreen.name;
        syncPolling();
    }
    // A closed card hands the reader back, or Nino's count stays too high...
    Component.onDestruction: {
        if (holding) cursor.release();
    }

    // Every reading is a chance to move (only while this card holds it)...
    property Connections readings: Connections {
        target: root.cursor
        function onLastReadingChanged() {
            if (!root.holding) return;
            root.fresh = true;
            root.update("cursor");
        }
    }

    // Put the card beside Nino (Placement.besideSpot), parked there...
    function spawnBeside(ninoCentre, ninoSize, ninoScreen) {
        const spot = besideSpot(ninoCentre, ninoSize, ninoScreen);
        fixedScreen = ninoScreen;
        home = spot;
        homeScreen = ninoScreen;
        surface.moveTo(spot.x, spot.y);
        placed = true;
    }

    // The spot beside a box (centre, size) on `monitor`, for this card...
    function besideSpot(centre, size, monitor) {
        return Placement.besideSpot({ centre: centre, size: size }, cardSize(), monitor, 8, { FollowMath: FollowMath });
    }

    // A corner card's spot in its stack, parked there on `monitor`: put
    // there the first time, glided to after (its stack moved up)...
    function stackAt(spot, monitor) {
        fixedScreen = monitor;
        home = spot;
        homeScreen = monitor;
        if (placed) {
            update("stack");
            return;
        }
        surface.moveTo(spot.x, spot.y);
        placed = true;
    }

    // Put the card at `spot` (global px) on `monitor`, parked there —
    // known before the card's windows exist (lore.md L97)...
    function spawnAt(spot, monitor) {
        fixedScreen = monitor;
        home = spot;
        homeScreen = monitor;
        surface.moveTo(spot.x, spot.y);
        placed = true;
    }

    // Park the card at `spot` (global px) on `monitor`, gliding there...
    function parkAt(spot, monitor) {
        fixedScreen = monitor;
        home = spot;
        homeScreen = monitor;
        target = "free";
        update("park");
    }

    // Where the card sits now, to come back to with restore()...
    function saved() {
        return { target: target, home: home, homeScreen: homeScreen, fixedScreen: fixedScreen };
    }

    // Back to a saved() spot (parked there, or following again)...
    function restore(spot) {
        fixedScreen = spot.fixedScreen;
        home = spot.home;
        homeScreen = spot.homeScreen;
        target = spot.target;
        update("restore");
    }

    // ● pressed: parked → follow the cursor; following → park right where
    // the card is now, on that monitor...
    function toggleFollow() {
        if (target === "cursor") {
            fixedScreen = surface.screen;
            makeHome();
            target = "free";
        } else {
            target = "cursor";
        }
    }

    // A drag just ended: parked, the drop is the new home, on its monitor.
    // Following, the card goes back to the cursor...
    function dropped() {
        fixedScreen = surface.screen;
        if (target === "free") makeHome();
        update("drop");
    }

    // Ask where the card belongs and glide there. Never mid-drag, never
    // before it's been placed...
    function update(cause) {
        if (!placed || surface.dragging) return;
        const spot = Placement.spotFor(placementState(), placementWorld(), { ScreenSpace: ScreenSpace, FollowMath: FollowMath });
        const heading = surface.destination();
        if (spot.x === heading.x && spot.y === heading.y) return;
        surface.glideTo(spot.x, spot.y);
    }

    // Everything Placement needs to know about the card's settings...
    function placementState() {
        return {
            target: target, screen: screen, contact: contact, anchor: null,
            home: home, homeScreen: homeScreen, fixedScreen: fixedScreen,
            cursorDistance: ConfigLoader.data.contextCards.cursorDistance
        };
    }

    // ...and about the world right now...
    function placementWorld() {
        return { cursor: freshCursor, centre: surface.destination(), size: cardSize(), screens: Quickshell.screens };
    }

    // Home = where the card is heading, on the monitor that holds it...
    function makeHome() {
        home = surface.destination();
        homeScreen = ScreenSpace.screenAt(Quickshell.screens, home.x, home.y) || surface.screen;
    }

    // Hold the shared reader exactly while needed — never twice...
    function syncPolling() {
        if (needsCursor === holding) return;
        holding = needsCursor;
        fresh = false;
        if (needsCursor) cursor.request();
        else cursor.release();
    }

    // The card's size on screen...
    function cardSize() {
        return { width: surface.item.width, height: surface.item.height };
    }
}
