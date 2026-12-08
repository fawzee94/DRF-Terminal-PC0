import QtQuick
import Quickshell
import Quickshell.Wayland
import "../lib"

// One open context card: its own surface (window, drag, screen crossing,
// set up like Nino's), its body, where it sits, and its cues. Spawned
// parked beside Nino (or centred on the cursor's monitor); ▼ closes it,
// ● switches park / follow. A keyboard card also takes the keyboard (on
// open, and on a click — other windows take it back by click), closes on
// Esc too, and is always reachable, whatever Nino's contact.
Scope {
    id: root

    // Its key in the open cards (the module, or "module/kind/id"), the
    // module, its card view's file, and the card's size (px) — from the
    // module's module.json "card" (or "cards")...
    required property string key
    required property string module
    required property string file
    required property real cardWidth
    required property real cardHeight
    // "fit": as tall as its view, cardHeight at most...
    required property bool fitHeight
    // Takes the keyboard (see above), and where it spawns: "beside" Nino or "centre"...
    required property bool keyboard
    required property string spot
    // Opened from another box (the deck view's card): its centre (global
    // px), size and screen name — and who opened it ("" = Nino)...
    required property real fromX
    required property real fromY
    required property real fromWidth
    required property real fromHeight
    required property string fromScreen
    required property string owner
    // Nino's surface and placement (the spawn spot, the shared cursor
    // reader, contact), and the theme views get — all handed in...
    required property var ninoSurface
    required property var ninoPosition
    // Which window is on top (Nino's and the cards'), handed in...
    required property var stacking
    required property var theme
    // The card's uses and its module's services (JSON text, from the
    // ListModel), and the module services that hold them...
    required property string usesJson
    required property string servicesJson
    required property var moduleServices
    // What the module handed this card's view when it opened it (JSON
    // text; "null" for a module's own card)...
    required property string argsJson
    // The module's own buttons for this card ([{ name, glyph }], JSON text)...
    required property string buttonsJson
    // Draw ● ▼ (popups don't). A corner card's place ({ corner, margin },
    // JSON text; "null" = none), its stack (module/kind) and screen name —
    // whoever holds the cards puts it in place (stackAt)...
    required property bool frameButtons
    required property string placeJson
    required property string stackKey
    required property string placeScreen
    // A popup (a menu): no drag; keys and chain set by whoever holds the
    // cards — `keyTarget` is the body of its chain's newest popup...
    required property bool popup
    property var keyTarget: null
    // The card as drawn (its body)...
    readonly property var body: surface.item
    // The close animation is playing (it can't be stopped or re-opened)...
    readonly property bool closing: cues.closing

    // The close animation has finished — whoever holds the cards drops it...
    signal closed()
    // The view asked for another of its module's cards, to open beside
    // this one (`from`: this card's box, as the deck view hands it)...
    signal openCardRequested(string kind, string id, var args, var from)
    // A popup's view asked to close its whole chain...
    signal closeChainRequested()

    // Spawned parked, beside where Nino is heading, or at a "centre" spot
    // worked out before the card was made (from: its point and screen)...
    Component.onCompleted: {
        // A new window draws above the rest...
        stacking.opened(surface);
        if (placeJson !== "null") return;
        if (spot === "centre") {
            placement.spawnAt({ x: fromX, y: fromY }, screenNamed(fromScreen));
            return;
        }
        if (owner !== "") {
            placement.spawnBeside({ x: fromX, y: fromY }, { width: fromWidth, height: fromHeight }, screenNamed(fromScreen));
            return;
        }
        const nino = ninoSurface.item;
        placement.spawnBeside(ninoSurface.destination(), { width: nino.width, height: nino.height }, ninoSurface.screen);
    }

    // The card's windows, set up like Nino's (same glide, edge hold, drag)...
    MultiScreenSurface {
        id: surface
        namespace: "nino-card"
        layer: WlrLayer.Overlay
        item: CardBody {
            module: root.module
            file: root.file
            theme: root.theme
            user: ({ module: root.module, uses: JSON.parse(root.usesJson), services: JSON.parse(root.servicesJson) })
            moduleServices: root.moduleServices
            width: root.cardWidth
            maxHeight: root.cardHeight
            fitHeight: root.fitHeight
            following: placement.target === "cursor"
            keyboard: root.keyboard
            // Closing: no more clicks or keys (a double Enter launches once)...
            enabled: !root.closing
            args: JSON.parse(root.argsJson)
            ownButtons: JSON.parse(root.buttonsJson)
            frameButtons: root.frameButtons
            popup: root.popup
            keyTarget: root.keyTarget
            onCloseRequested: root.close()
            onOpenCardRequested: (kind, id, args) => root.openCardRequested(kind, id, args, root.box())
            onCloseChainRequested: root.closeChainRequested()
        }
        chaseStep: root.ninoSurface.chaseStep
        chaseSettings: root.ninoSurface.chaseSettings
        // Avoid: clicks pass through the card, as they do through Nino...
        clickThrough: placement.contact === "avoid"
        // ...and the keyboard goes back as soon as it starts closing...
        keyboard: root.keyboard && !root.closing
        // A popup stays where it opened...
        draggable: !root.popup
        edgeHold: root.ninoSurface.edgeHold
        dragPopDistance: root.ninoSurface.dragPopDistance
        pointerPopDistance: root.ninoSurface.pointerPopDistance
        // Only a following card is pushed across edges by the cursor...
        pointer: placement.screen === "cursor" ? placement.freshCursor : null
        dragThreshold: root.ninoSurface.dragThreshold
        onDragEnded: placement.dropped()
        // Pressed: brought above whatever covers it...
        onPressedOn: root.stacking.raise(surface)
        onClicked: (button, x, y) => root.clickedAt(button, x, y)
    }

    // Parked or following; contact is Nino's...
    CardPlacement {
        id: placement
        surface: surface
        cursor: root.ninoPosition.cursor
        // A keyboard card is always reachable: a click is how it gets the
        // keyboard back — so is one opened from the deck view (avoid would
        // let clicks fall through and close the view)...
        contact: root.keyboard || root.owner !== "" ? "interact" : root.ninoPosition.contact
    }

    // Launch, close, drag hold, squish — the same cues as Nino...
    Cues {
        id: cues
        body: surface.item
        placement: placement
        surface: surface
        onClosed: root.closed()
    }

    // A corner card's spot in its stack (centre, global px) on `monitor`:
    // the first time it's put there, then it glides to each new spot...
    function stackAt(spot, monitor) {
        placement.stackAt(spot, monitor);
    }

    // Lent to another owner (the deck view): where it sat and who held it
    // before, to go back to — null when not lent...
    property var lent: null

    // Lent: glide to `spot` (centre, global px) on `monitor`, parked there,
    // keeping where it was and its owner then...
    function lendTo(spot, monitor) {
        lent = { spot: placement.saved(), owner: owner };
        placement.parkAt(spot, monitor);
        // Older than the deck view's window: brought above it...
        stacking.raise(surface);
    }

    // Lent beside a box (from: centre, size, screen name — as box() gives)...
    function lendBeside(from) {
        const monitor = screenNamed(from.screen);
        lendTo(placement.besideSpot({ x: from.x, y: from.y }, { width: from.width, height: from.height }, monitor), monitor);
    }

    // Given back: to where it sat before being lent...
    function giveBack() {
        if (lent !== null) placement.restore(lent.spot);
        lent = null;
    }

    // Play the close animation, then signal closed (only once)...
    function close() {
        if (!closing) cues.close();
    }

    // A left click on a button does its job — a module's own button goes
    // to its view; any other click goes to the view as a tap (the card
    // owns every press, so a drag works from anywhere on it)...
    function clickedAt(button, x, y) {
        const name = button === "left" ? surface.item.buttonAt(x, y) : "";
        if (name === "close") close();
        else if (name === "follow") placement.toggleFollow();
        else if (name !== "") surface.item.press(name);
        else surface.item.tapAt(button, x, y);
    }

    // This card's box: centre (global px), size, screen name, and itself
    // as the owner...
    function box() {
        return { x: surface.globalX, y: surface.globalY, width: cardWidth, height: surface.item.height,
            screen: surface.screen.name, owner: key };
    }

    // The screen with this name, else the first...
    function screenNamed(name) {
        return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0];
    }
}
