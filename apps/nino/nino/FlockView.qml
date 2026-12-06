import QtQuick
import Quickshell
import Quickshell.Wayland
import "../config"
import "DeckSpread.js" as DeckSpread
import "Flock.js" as Flock

// The flock: while the shown state's overflow is "flock", every page of
// it is its own card flying around Nino (the leader) like a boid
// (Flock.js). One see-through window on the leader's monitor holds them
// all. The motion is ticked only until the flock settles; the leader
// moving (or the pages changing) starts it again. Folded (IPC toggleFold,
// Nino hidden, or the state left) the pages fly into the leader and ride
// there tucked; leaving the state, the window goes once they're in.
Scope {
    id: root

    // Nino's surface (the leader: its centre, screen, size) and the module
    // services, handed in...
    required property var ninoSurface
    required property var moduleServices
    // The shown state's config (Body's stateConfig), handed in...
    required property var stateConfig
    // Where Nino sits (its contact, the cursor) and the open context cards,
    // handed in...
    required property var ninoPosition
    required property var contextCards
    // The pointer is over the leader (handed in: Body's hovered), and Nino
    // is hidden (handed in: Cues' hidden)...
    property bool leaderHovered: false
    property bool hidden: false
    // The pointer is over a page...
    property bool pagesHovered: false
    // Hovering any card of the flock holds it still (pages ease to a
    // stop) — except during a drag, when the rest go on around it...
    readonly property bool frozen: active && (leaderHovered || pagesHovered) && !dragging
    // A page is being dragged...
    property bool dragging: false
    onFrozenChanged: settled = false
    // Contact avoid: pages flee the cursor and let clicks through, like Nino...
    readonly property bool avoids: active && ninoPosition.contact === "avoid"
    // The system's drag distance: a press moving less is a click...
    readonly property real dragThreshold: Qt.styleHints.startDragDistance
    // Wanted: the shown state is a flock and a monitor exists — only once
    // the shell is built: reading Nino's position while it's still being
    // made loops its bindings (lore.md L100)...
    readonly property bool wanted: started && stateConfig.overflow === "flock" && ninoSurface.screen !== null
    property bool started: false
    Component.onCompleted: Qt.callLater(() => started = true)
    // The state left: its pages are flying back in before the window goes...
    property bool leaving: false
    // Showing: wanted, or the last flight in...
    readonly property bool active: wanted || leaving
    // The flock's state config — kept while leaving (the shown state has
    // moved on by then)...
    property var config: ({})
    // Folded by IPC toggleFold (cleared on leaving)...
    property bool userFolded: false
    // The pages fly into the leader and ride there...
    readonly property bool folded: userFolded || hidden || leaving
    onFoldedChanged: settled = false
    // The pages' motion: [{ x, y, vx, vy, pinned }], global centres...
    property var flock: []
    // Nothing moving: the ticking waits for a change...
    property bool settled: true
    // The leader where the last tick saw it, and when (ms), for its speed...
    property var lastLeader: null
    property real lastTick: 0

    // The leader moved: the flock follows...
    Connections {
        target: root.ninoSurface
        function onGlobalXChanged() { root.settled = false; }
        function onGlobalYChanged() { root.settled = false; }
    }
    // Contact avoid: a cursor near a page wakes the flock (only then — the
    // cursor is read every frame)...
    Connections {
        target: root.ninoPosition
        function onFreshCursorChanged() {
            const c = root.ninoPosition.freshCursor;
            if (root.avoids && c && Flock.nearAny(root.flock, c, root.pageSize(), root.config.cursorDistance.targetDistance)) root.settled = false;
        }
    }
    // The leader changed monitor: the pages can't follow it across, so
    // they start over on its new one, bursting out of it (or tucked in,
    // folded); leaving, they're simply gone...
    Connections {
        target: root.ninoSurface
        function onScreenChanged() {
            if (!root.active || root.ninoSurface.screen === null) return;
            if (root.leaving) root.reset();
            else root.restartOnLeader();
        }
    }
    // Entering (or coming back mid-flight): this state's config; leaving:
    // context cards closed, pages fly in, the window goes after (tick)...
    onWantedChanged: {
        if (wanted) {
            leaving = false;
            config = stateConfig;
            return;
        }
        contextCards.closeOwnedBy("flock");
        if (flock.length > 0 && ninoSurface.screen !== null) leaving = true;
        else reset();
    }
    // An edited config (a reload) while shown...
    onStateConfigChanged: if (wanted) config = stateConfig

    // One tick per frame while the flock is moving...
    Timer {
        interval: 16
        repeat: true
        running: root.active && !root.settled
        onRunningChanged: if (running) root.lastTick = Date.now();
        onTriggered: root.tick()
    }

    // Made while the flock shows, gone with its cards and their modules...
    LazyLoader {
        active: root.active
        PanelWindow {
            id: window

            // The state's config split into pages, like a deck...
            readonly property var pageState: DeckSpread.asDeck(root.config)

            screen: root.ninoSurface.screen
            WlrLayershell.namespace: "nino-flock"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            // The whole screen, see-through, other panels' room ignored (lore.md L80)...
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            // Only the pages catch clicks (none with contact avoid) — every
            // other spot passes through (lore.md L62)...
            mask: Region { regions: pageRegions.instances }
            // Over a page: the window only takes the pointer there (the mask)...
            HoverHandler { onHoveredChanged: root.pagesHovered = hovered }
            Variants {
                id: pageRegions
                model: root.avoids || root.folded ? [] : root.flock.map((p, i) => i)
                Region {
                    required property int modelData
                    readonly property var spot: root.flock[modelData]
                    x: spot ? spot.x - window.screen.x - window.pageState.width / 2 : 0
                    y: spot ? spot.y - window.screen.y - window.pageState.height / 2 : 0
                    width: spot ? window.pageState.width : 0
                    height: spot ? window.pageState.height : 0
                }
            }

            // Presses on a page no module takes: a click (to click routing)
            // or, past the drag distance, a drag of that page. Declared
            // before the cards, so a module's own MouseArea (a slider) gets
            // its press first...
            MouseArea {
                property int held: -1
                property real pressX: 0
                property real pressY: 0
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onPressed: mouse => {
                    held = mouse.button === Qt.LeftButton ? root.pageIndexAt(cards, mouse.x, mouse.y) : -1;
                    pressX = mouse.x;
                    pressY = mouse.y;
                }
                onPositionChanged: mouse => {
                    if (held === -1) return;
                    if (!clickSource.dragging && Math.hypot(mouse.x - pressX, mouse.y - pressY) < root.dragThreshold) return;
                    clickSource.dragging = true;
                    root.dragging = true;
                    root.holdPage(held, window.screen.x + mouse.x, window.screen.y + mouse.y);
                }
                onReleased: mouse => {
                    if (clickSource.dragging) root.releasePage(held);
                    else clickSource.clicked(root.buttonName(mouse.button), mouse.x, mouse.y);
                    clickSource.dragging = false;
                    root.dragging = false;
                    held = -1;
                }
            }

            // What ClickRouting listens to, as it does Nino's surface...
            QtObject {
                id: clickSource
                property bool dragging: false
                signal clicked(string button, real x, real y)
            }

            // What ClickRouting asks, as it does Nino's body: each question
            // goes to the page under the point, in that page's coordinates;
            // the commands are the state's clicks...
            QtObject {
                id: pagesBody
                readonly property var clicks: root.config.clicks
                // The page last asked about: a card-opening click opens its
                // context card beside this one...
                property var lastPage: null
                function tapAt(gesture, x, y) {
                    const page = root.pageAt(cards, x, y);
                    return page !== null && page.tapAt(gesture, x - page.x, y - page.y);
                }
                function wantsTap(gesture, x, y) {
                    const page = root.pageAt(cards, x, y);
                    return page !== null && page.wantsTap(gesture, x - page.x, y - page.y);
                }
                function cardAt(x, y) {
                    const page = root.pageAt(cards, x, y);
                    lastPage = page;
                    return page === null ? null : page.cardAt(x - page.x, y - page.y);
                }
            }

            // Single / double, to the module under the click, else the state's
            // command; a card-opening click toggles the module's context card
            // beside the page...
            ClickRouting {
                surface: clickSource
                body: pagesBody
                onCardToggled: (module, card) => root.contextCards.toggle(module, card, "beside", root.besideBox(pagesBody.lastPage, window.screen))
            }

            // One row per page. A ListModel, not a number: a count change
            // keeps the cards already there (lore.md L85)...
            ListModel { id: pages; ListElement { card: 0 } }

            Repeater {
                id: cards
                model: pages
                delegate: Card {
                    required property int index
                    // This page's spot (none yet: hidden until the first tick)...
                    readonly property var spot: index < root.flock.length ? root.flock[index] : null
                    // How much of it shows (Flock.js reveal): grows and fades in
                    // bursting out of the leader, shrinks folding back in...
                    readonly property real out: spot && spot.reveal !== undefined ? spot.reveal : 0
                    stateConfig: window.pageState
                    moduleServices: root.moduleServices
                    page: index
                    visible: spot !== null && !spot.tucked && out > 0.02
                    scale: out
                    opacity: out
                    width: window.pageState.width
                    height: window.pageState.height
                    radius: window.pageState.radius
                    x: spot ? spot.x - window.screen.x - width / 2 : 0
                    y: spot ? spot.y - window.screen.y - height / 2 : 0
                    // The first card knows how many pages the state makes...
                    onPageCountChanged: if (index === 0) root.matchPages(pages, pageCount)
                    Component.onCompleted: if (index === 0) root.matchPages(pages, pageCount)
                }
            }
        }
    }

    // One step of the flock: the leader's speed from where it was, the
    // pages moved by Flock.js; settled stops the ticking...
    function tick() {
        const now = Date.now();
        const dt = Math.max(0.001, (now - lastTick) / 1000);
        lastTick = now;
        const here = { x: ninoSurface.globalX, y: ninoSurface.globalY };
        const leader = lastLeader === null ? { x: here.x, y: here.y, vx: 0, vy: 0 }
            : { x: here.x, y: here.y, vx: (here.x - lastLeader.x) / dt, vy: (here.y - lastLeader.y) / dt };
        lastLeader = here;
        const screen = ninoSurface.screen;
        const world = {
            size: pageSize(),
            area: { x: screen.x, y: screen.y, width: screen.width, height: screen.height },
            cursor: avoids ? ninoPosition.freshCursor : null
        };
        const settings = { gap: config.flock.gap, speed: config.flock.speed,
            fleeDistance: config.cursorDistance.targetDistance, frozen: frozen, folded: folded };
        const result = Flock.step(flock, leader, world, settings, dt);
        flock = result.pages;
        settled = result.settled;
        // Left, and every page is in: the window goes...
        if (leaving && settled) reset();
    }

    // Fold the pages into the leader, or let them out (IPC toggleFold)...
    function toggleFold() {
        if (wanted) userFolded = !userFolded;
    }

    // Every page back on the leader — tucked if folded, else to burst out...
    function restartOnLeader() {
        flock = flock.map(p => ({ x: ninoSurface.globalX, y: ninoSurface.globalY, vx: 0, vy: 0, pinned: false, tucked: folded }));
        lastLeader = null;
        settled = false;
    }

    // Gone: nothing kept for next time...
    function reset() {
        leaving = false;
        userFolded = false;
        flock = [];
        settled = true;
        lastLeader = null;
        pagesHovered = false;
        dragging = false;
    }

    // A page held by a drag: pinned where the pointer is (global px)...
    function holdPage(index, x, y) {
        flock = flock.map((p, i) => i === index ? Object.assign({}, p, { x: x, y: y, vx: 0, vy: 0, pinned: true }) : p);
        settled = false;
    }

    // Let go: the flock pulls it back...
    function releasePage(index) {
        flock = flock.map((p, i) => i === index ? Object.assign({}, p, { pinned: false }) : p);
        settled = false;
    }

    // Every box's size: the flock state's...
    function pageSize() {
        return { width: config.width, height: config.height };
    }

    // The shown page under a point in the window, or null; its index, or -1...
    function pageAt(repeater, x, y) {
        const i = pageIndexAt(repeater, x, y);
        return i === -1 ? null : repeater.itemAt(i);
    }
    function pageIndexAt(repeater, x, y) {
        for (let i = 0; i < repeater.count; i++) {
            const page = repeater.itemAt(i);
            if (page && page.visible && x >= page.x && x < page.x + page.width && y >= page.y && y < page.y + page.height) return i;
        }
        return -1;
    }

    // A page as a context card's spawn box: centre in global px...
    function besideBox(page, screen) {
        return { x: screen.x + page.x + page.width / 2, y: screen.y + page.y + page.height / 2,
            width: page.width, height: page.height, screen: screen.name, owner: "flock" };
    }

    // A mouse button as click routing names it...
    function buttonName(button) {
        return button === Qt.RightButton ? "right" : button === Qt.MiddleButton ? "middle" : "left";
    }

    // As many pages in the model as the state makes; new pages start on
    // the leader (Flock.js spreads them), gone ones are dropped...
    function matchPages(model, count) {
        const want = Math.max(1, count);
        while (model.count < want) model.append({ card: model.count });
        while (model.count > want) model.remove(model.count - 1);
        const start = { x: ninoSurface.globalX, y: ninoSurface.globalY, vx: 0, vy: 0, pinned: false, tucked: folded };
        const next = flock.slice(0, want);
        while (next.length < want) next.push(Object.assign({}, start));
        flock = next;
        settled = false;
    }
}
