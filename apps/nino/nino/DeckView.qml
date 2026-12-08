import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../config"
import "../lib"
import "DeckSpread.js" as DeckSpread
import "Formation.js" as Formation

// The deck view: a leader card in the middle of the dimmed screen Nino is
// on, and every deck card of the state named in config `deckView` around
// it (Formation.js: rings, spiral or rows), every module live. The
// leader's clicks are config `deckView.clicks`. Cards burst out of the
// leader on open and fly back in on exit (and on fold); a dragged card
// springs back to its spot. Esc, a reload or its screen being unplugged
// closes it (it stays on the screen it opened on
// while Nino moves on); a press on empty space does nothing. Nino itself
// is left alone.
Scope {
    id: root

    // Nino's surface (its screen) and the module services, handed in...
    required property var ninoSurface
    required property var moduleServices
    // The open context cards — a spread card's card-opening click toggles one...
    required property var contextCards
    // Open now (true until the exit's flight in is over)...
    property bool open: false
    // Exiting: the cards fly into the leader, then the window goes...
    property bool leaving: false
    // Folded by IPC toggleFold: the cards ride in the leader, the view stays...
    property bool folded: false
    // False until the window is built: cards start in the leader, then burst out...
    property bool spreadOut: false
    // The cards sit in the leader...
    readonly property bool tucked: !spreadOut || folded || leaving
    // The context cards open in the view when it last exited (describe()),
    // to come back next time it opens — kept in deckview.json across
    // restarts, saved on every change...
    property var remembered: []
    // This opening's remembered cards are back (done once)...
    property bool broughtBack: false
    // Saved only once the file's been read — the starting [] would
    // otherwise overwrite it before it's read...
    property bool memoryRead: false
    onRememberedChanged: if (memoryRead) memoryFile.setText(JSON.stringify(remembered))

    // Last run's memory; missing or broken is fine (nothing remembered).
    // Blocking writes: the save on quit lands before the process ends...
    FileView {
        id: memoryFile
        path: Quickshell.statePath("deckview.json")
        blockLoading: true
        blockWrites: true
        printErrors: false
    }
    Component.onCompleted: {
        remembered = root.readMemory(memoryFile.text());
        memoryRead = true;
    }
    // Quit with the view open: remember its cards (they go with the process)...
    Component.onDestruction: if (open && !leaving) remembered = contextCards.openedFrom("deckView").map(card => contextCards.describe(card, screen))
    // The system's drag distance: a press moving less is a click...
    readonly property real dragThreshold: Qt.styleHints.startDragDistance
    // The state shown, fixed while open (a reload closes the view)...
    property string stateName: ""

    // The screen it opened on — Nino's then. It stays there while Nino
    // moves on (screen "cursor" hops monitors)...
    property var screen: null

    // Close on a reload: it rebuilds everything (lore.md L75)...
    readonly property bool reloading: ConfigLoader.reloading

    onReloadingChanged: if (reloading) closeNow()

    // Its screen unplugged: nowhere to show the view. A gone screen isn't
    // announced on `screen` itself, so watch the list...
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.open && Quickshell.screens.indexOf(root.screen) === -1) root.closeNow();
        }
    }

    // Made on open, destroyed on close — the cards and their modules with it...
    LazyLoader {
        active: root.open
        PanelWindow {
            id: window

            // The state's config, always split into deck cards...
            readonly property var deckState: DeckSpread.asDeck(ConfigLoader.data.states[root.stateName])
            // Warned once per opening. Laid out by the screen's size: the
            // window starts at 100 × 100 until the compositor sizes it...
            property bool warned: false
            readonly property var spread: Formation.slots(ConfigLoader.data.deckView.layout, pages.count, { width: deckState.width, height: deckState.height }, ConfigLoader.data.deckView.gap, root.screen)

            screen: root.screen
            WlrLayershell.namespace: "nino-deck"
            // Over everything, like Nino (on Top it sits under Mango's
            // special tag), and raised once made: under Mango a card raised
            // earlier would otherwise draw over it. Lent cards are raised
            // after it...
            WlrLayershell.layer: deckHop.layer
            // Keys only once clicked (other monitors keep their typing) —
            // also from a keyboard card: a click on the view takes them back
            // (Esc exits), a click on the card gives them to it again...
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            // Cover the whole screen, ignoring other panels' room (lore.md L80)...
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: Qt.rgba(0, 0, 0, 0.35)

            LayerHop {
                id: deckHop
                home: WlrLayer.Overlay
                frames: keys.Window.window
                // Once per opening, only while still open (a late hop mustn't
                // reopen cards mid-exit)...
                onRaised: if (root.open && !root.leaving && !root.broughtBack) root.bringBackCards()
            }
            Component.onCompleted: deckHop.raise()

            // Built: one short beat for the cards to be made, then they burst out.
            // ponytail: a fixed 30 ms wait; cards made later just appear on their spot...
            Timer {
                interval: 30
                running: true
                onTriggered: root.spreadOut = true
            }

            onSpreadChanged: if (spread.tooMany && !warned) {
                warned = true;
                console.warn(`[DeckView] ${root.stateName}: ${pages.count} cards, not all fit the screen`);
            }

            // One row per card. A ListModel, not a number: a count change
            // keeps the cards already there (lore.md L85)...
            ListModel { id: pages; ListElement { card: 0 } }

            // Clicks go to click routing (empty space: nothing); a left
            // press on a deck card that moves past the drag distance drags
            // it instead. Declared before the cards, so a module's own
            // MouseArea (a slider) gets its press first...
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                // The deck card pressed, where the press started, and where
                // on the card it was held...
                property var held: null
                property point pressAt
                property point grab
                onPressed: mouse => {
                    clickSource.dragging = false;
                    held = mouse.button === Qt.LeftButton ? root.cardAt(cards, mouse.x, mouse.y) : null;
                    pressAt = Qt.point(mouse.x, mouse.y);
                    if (held !== null) grab = Qt.point(mouse.x - held.x, mouse.y - held.y);
                }
                onPositionChanged: mouse => {
                    if (held === null) return;
                    if (!held.dragging && Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) < root.dragThreshold) return;
                    // Where it goes first, then let go of its spot (no jump)...
                    held.dragX = mouse.x - grab.x;
                    held.dragY = mouse.y - grab.y;
                    held.dragging = true;
                    clickSource.dragging = true;
                }
                // Let go: it springs back to its spot...
                onReleased: {
                    if (held !== null) held.dragging = false;
                    held = null;
                }
                // A drag isn't a click...
                onClicked: mouse => { if (!clickSource.dragging) clickSource.clicked(root.buttonName(mouse.button), mouse.x, mouse.y); }
            }

            // What ClickRouting listens to, as it does Nino's surface:
            // clicks, and a card drag (it drops a click waiting for its double)...
            QtObject {
                id: clickSource
                property bool dragging: false
                signal clicked(string button, real x, real y)
            }

            // What ClickRouting asks, as it does Nino's body: each question
            // goes to the card under the point, in that card's coordinates.
            // The leader takes its own commands as taps; anywhere else no
            // command runs (empty space does nothing)...
            QtObject {
                id: spreadBody
                readonly property var clicks: ({ left: "", middle: "", right: "", doubleLeft: "", doubleMiddle: "", doubleRight: "" })
                function tapAt(gesture, x, y) {
                    if (root.onLeader(leader, x, y)) return root.runLeader(gesture);
                    const card = root.cardAt(cards, x, y);
                    return card !== null && card.tapAt(gesture, x - card.x, y - card.y);
                }
                function wantsTap(gesture, x, y) {
                    if (root.onLeader(leader, x, y)) return root.leaderCommand(gesture) !== "";
                    const card = root.cardAt(cards, x, y);
                    return card !== null && card.wantsTap(gesture, x - card.x, y - card.y);
                }
                // The spread card last asked about: a card-opening click
                // opens its context card beside this one...
                property var lastCard: null
                function cardAt(x, y) {
                    const card = root.cardAt(cards, x, y);
                    lastCard = card;
                    return card === null ? null : card.cardAt(x - card.x, y - card.y);
                }
            }

            // Single / double, to the module under the click (nothing else);
            // a card-opening click toggles the module's context card...
            ClickRouting {
                surface: clickSource
                body: spreadBody
                // A card open elsewhere comes into the view; open here, it closes...
                onCardToggled: (module, card) => root.contextCards.toggleFrom(module, card, root.besideBox(spreadBody.lastCard))
            }

            // Esc: this item holds the keys...
            Item {
                id: keys
                focus: true
                Keys.onEscapePressed: root.close()
                // The window only gets keys once active — take the focus then...
                readonly property bool windowActive: Window.active
                onWindowActiveChanged: if (windowActive) forceActiveFocus()
            }

            // The leader: an empty card (frame, filling symbol) in the middle...
            Card {
                id: leader
                stateConfig: Object.assign({}, window.deckState, { modules: [], overflow: "none" })
                width: window.deckState.width
                height: window.deckState.height
                radius: window.deckState.radius
                x: (window.width - width) / 2
                y: (window.height - height) / 2
            }

            Repeater {
                id: cards
                model: pages
                delegate: Card {
                    required property int index
                    readonly property var spot: index < window.spread.shown ? window.spread.spots[index] : null
                    // Held by a drag, and where the drag has it...
                    property bool dragging: false
                    property real dragX: 0
                    property real dragY: 0
                    stateConfig: window.deckState
                    moduleServices: root.moduleServices
                    page: index
                    // Gone once shrunk into the leader (no clicks either)...
                    visible: spot !== null && scale > 0.02
                    // Its spot (Formation spots are centres around the
                    // leader's), or the leader while tucked; the dragged one
                    // follows the pointer, above the rest...
                    x: dragging ? dragX : spot && !root.tucked ? leader.x + spot.x : leader.x
                    y: dragging ? dragY : spot && !root.tucked ? leader.y + spot.y : leader.y
                    z: dragging ? 1 : 0
                    // Grows and fades in coming out, shrinks folding in...
                    scale: root.tucked ? 0 : 1
                    opacity: scale
                    // A springy flight to wherever it belongs (not while dragged)...
                    Behavior on x { enabled: !dragging; SpringAnimation { spring: 3; damping: 0.25 } }
                    Behavior on y { enabled: !dragging; SpringAnimation { spring: 3; damping: 0.25 } }
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                    width: window.deckState.width
                    height: window.deckState.height
                    radius: window.deckState.radius
                    // The first card knows how many cards the state makes...
                    onPageCountChanged: if (index === 0) root.matchPages(pages, pageCount)
                    Component.onCompleted: if (index === 0) root.matchPages(pages, pageCount)
                }
            }
        }
    }

    // The exit's flight in: the window goes once it's over.
    // ponytail: a fixed time for the springs; wait on each card's animation if it ever cuts one short...
    Timer {
        id: exitFlight
        interval: 450
        onTriggered: root.closeNow()
    }

    // Open (named state checked) or exit; toggled mid-exit, it spreads again...
    function toggle() {
        if (leaving) {
            exitFlight.stop();
            leaving = false;
        } else if (open) close();
        else openView();
    }

    // Fold the cards into the leader, or burst them out again (open only)...
    function toggleFold() {
        if (open && !leaving) folded = !folded;
    }

    // Exit: the cards fly into the leader, then the window goes. Context
    // cards in the view are put away now...
    function close() {
        if (!open || leaving) return;
        leaving = true;
        stowCards();
        exitFlight.start();
    }

    // Gone at once (a reload, the screen unplugged, the flight over)...
    function closeNow() {
        if (open && !leaving) stowCards();
        exitFlight.stop();
        open = false;
        leaving = false;
    }

    // The context cards in the view are remembered, then put away: a lent
    // one goes back where it came from, the rest close...
    function stowCards() {
        const inView = contextCards.openedFrom("deckView");
        remembered = inView.map(card => contextCards.describe(card, screen));
        for (const card of inView) {
            if (card.lent !== null) contextCards.giveBack(card);
            else card.close();
        }
    }

    // The remembered cards come back where they were (as a share of the
    // screen): one open elsewhere is lent to the view, the rest open. One
    // that can't open any more is forgotten...
    function bringBackCards() {
        broughtBack = true;
        remembered = remembered.filter(card => {
            const spot = { x: screen.x + card.x * screen.width, y: screen.y + card.y * screen.height };
            return contextCards.lend(card.key, "deckView", spot, screen) || contextCards.openDescribed(card, spot, screen.name, "deckView");
        });
    }

    // Open on the configured state — refused, with a warning, if there is none...
    function openView() {
        const name = ConfigLoader.data.deckView.state;
        if (name === "" || !ConfigLoader.data.states.hasOwnProperty(name)) {
            console.warn(`[DeckView] config deckView.state "${name}" is not a state — nothing to show`);
            return;
        }
        stateName = name;
        screen = ninoSurface.screen;
        // Always opens spread, bursting out of the leader...
        folded = false;
        spreadOut = false;
        broughtBack = false;
        open = true;
    }

    // The shown card under a point in the window, or null...
    function cardAt(repeater, x, y) {
        for (let i = 0; i < repeater.count; i++) {
            const card = repeater.itemAt(i);
            if (card && card.visible && x >= card.x && x < card.x + card.width && y >= card.y && y < card.y + card.height) return card;
        }
        return null;
    }

    // deckview.json's text → the remembered cards: only entries with a
    // key, a module and a spot survive; anything else → none...
    function readMemory(text) {
        try {
            const list = JSON.parse(text);
            return Array.isArray(list) ? list.filter(c => c !== null && typeof c === "object"
                && typeof c.key === "string" && typeof c.module === "string"
                && typeof c.x === "number" && typeof c.y === "number") : [];
        } catch (e) {
            return [];
        }
    }

    // Runs shell commands for the leader's clicks...
    CommandRunner { id: runner }

    // Is (x, y) on the leader card?
    function onLeader(leader, x, y) {
        return x >= leader.x && x < leader.x + leader.width && y >= leader.y && y < leader.y + leader.height;
    }

    // The leader's command for a gesture ("" = nothing)...
    function leaderCommand(gesture) {
        return ConfigLoader.data.deckView.clicks[gesture];
    }

    // Run the leader's command: taken if there is one...
    function runLeader(gesture) {
        const command = leaderCommand(gesture);
        runner.run(command);
        return command !== "";
    }

    // A spread card as a context card's spawn box: centre in global px...
    function besideBox(card) {
        return { x: screen.x + card.x + card.width / 2, y: screen.y + card.y + card.height / 2,
            width: card.width, height: card.height, screen: screen.name, owner: "deckView" };
    }

    // A mouse button as click routing names it...
    function buttonName(button) {
        return button === Qt.RightButton ? "right" : button === Qt.MiddleButton ? "middle" : "left";
    }

    // Add or drop rows at the end until there's one per card...
    function matchPages(model, count) {
        const want = Math.max(1, count);
        while (model.count < want) model.append({ card: model.count });
        while (model.count > want) model.remove(model.count - 1);
    }
}
