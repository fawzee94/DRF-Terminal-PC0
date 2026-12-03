import QtQuick
import Quickshell
import Quickshell.Wayland
import "../config"
import "DeckSpread.js" as DeckSpread

// The deck view: every deck card of the state named in config `deckView`,
// side by side over the dimmed screen Nino is on, every module live. Esc,
// a press off the cards, a reload or its screen being unplugged closes it
// (it stays on the screen it opened on while Nino moves on). Nino
// itself is left alone.
Scope {
    id: root

    // Nino's surface (its screen) and the module services, handed in...
    required property var ninoSurface
    required property var moduleServices
    // The open context cards — a spread card's card-opening click toggles one...
    required property var contextCards
    // Open now...
    property bool open: false
    // The state shown, fixed while open (a reload closes the view)...
    property string stateName: ""

    // The screen it opened on — Nino's then. It stays there while Nino
    // moves on (screen "cursor" hops monitors)...
    property var screen: null

    // Close on a reload: it rebuilds everything (lore.md L75)...
    readonly property bool reloading: ConfigLoader.reloading

    onReloadingChanged: if (reloading) close()

    // Its screen unplugged: nowhere to show the view. A gone screen isn't
    // announced on `screen` itself, so watch the list...
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.open && Quickshell.screens.indexOf(root.screen) === -1) root.close();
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
            readonly property var spread: DeckSpread.layout(pages.count, deckState.width, deckState.height, root.screen.width, root.screen.height, ConfigLoader.data.deckView.gap)

            screen: root.screen
            WlrLayershell.namespace: "nino-deck"
            WlrLayershell.layer: WlrLayer.Overlay
            // The keyboard, unless a keyboard context card (the launcher) holds it...
            WlrLayershell.keyboardFocus: root.contextCards.keyboardOpen ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            // Cover the whole screen, ignoring other panels' room (lore.md L80)...
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: Qt.rgba(0, 0, 0, 0.15)

            onSpreadChanged: if (spread.tooMany && !warned) {
                warned = true;
                console.warn(`[DeckView] ${root.stateName}: ${pages.count} cards, not all fit the screen`);
            }

            // One row per card. A ListModel, not a number: a count change
            // keeps the cards already there (lore.md L85)...
            ListModel { id: pages; ListElement { card: 0 } }

            // A press off the cards closes the view; a click on a card goes
            // to click routing. Declared before the cards, so a module's own
            // MouseArea (a slider) gets its press first...
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onPressed: mouse => { if (root.cardAt(cards, mouse.x, mouse.y) === null) root.close(); }
                onClicked: mouse => clickSource.clicked(root.buttonName(mouse.button), mouse.x, mouse.y)
            }

            // What ClickRouting listens to, as it does Nino's surface: clicks,
            // and never a drag (the view doesn't move)...
            QtObject {
                id: clickSource
                readonly property bool dragging: false
                signal clicked(string button, real x, real y)
            }

            // What ClickRouting asks, as it does Nino's body: each question
            // goes to the card under the point, in that card's coordinates.
            // No `clicks` commands: those steer Nino, which the view leaves
            // alone (author, 2026-12-01)...
            QtObject {
                id: spreadBody
                readonly property var stateConfig: ({ clicks: { left: "", middle: "", right: "", doubleLeft: "", doubleMiddle: "", doubleRight: "" } })
                function tapAt(gesture, x, y) {
                    const card = root.cardAt(cards, x, y);
                    return card !== null && card.tapAt(gesture, x - card.x, y - card.y);
                }
                function wantsTap(gesture, x, y) {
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
                onCardToggled: (module, card) => root.contextCards.toggle(module, card, "beside", root.besideBox(spreadBody.lastCard))
            }

            // Esc: this item holds the keys...
            Item {
                id: keys
                focus: true
                Keys.onEscapePressed: if (!root.contextCards.keyboardOpen) root.close()
                // The window only gets keys once active — take the focus then...
                readonly property bool windowActive: Window.active
                onWindowActiveChanged: if (windowActive) forceActiveFocus()
            }

            Repeater {
                id: cards
                model: pages
                delegate: Card {
                    required property int index
                    readonly property var spot: index < window.spread.shown ? window.spread.spots[index] : null
                    stateConfig: window.deckState
                    moduleServices: root.moduleServices
                    page: index
                    visible: spot !== null
                    x: spot ? spot.x : 0
                    y: spot ? spot.y : 0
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

    // Open (named state checked) or close...
    function toggle() {
        if (open) close();
        else openView();
    }

    // Close, with every context card opened from the view...
    function close() {
        open = false;
        contextCards.closeOwnedBy("deckView");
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
