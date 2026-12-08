import QtQuick
import Quickshell
import Quickshell.Wayland
import "ScreenSpace.js" as ScreenSpace

// One item that can live anywhere across all monitors. Makes one
// transparent, click-through layer-shell window per screen and keeps the
// item inside the window of the screen its global point is on, moving it
// between windows as the point crosses screens (lore.md L24 — the item
// keeps its state). Only the item catches clicks (L62). Optional drag to
// move, which works across monitors (L63) and starts once a left press
// moves past `dragThreshold`; any press that doesn't is reported as a click. Optional edge hold: the item
// never straddles two monitors — it is held flush at the edge, reports
// how hard a pointer pushes past it, and pops over once pushed far enough.
// Optional keyboard (on demand, on the item's screen: keys on open, given
// up on a click elsewhere, taken back on a click on the item).
// Reusable: everything comes in as properties, nothing project-specific.
Scope {
    id: root

    // The item to show — this component takes over its parent and x/y...
    required property Item item
    // Layer-shell tag for compositor rules (blur, opacity...); set once...
    property string namespace: "quickshell"
    // Which layer-shell layer the windows sit on...
    property int layer: WlrLayer.Top

    // Bring the windows to the top of their layer (LayerHop)...
    function raise() {
        hop.raise();
    }

    // The hop that raises them, drawn by the window holding the item...
    property LayerHop hop: LayerHop {
        home: root.layer
        frames: root.item ? root.item.Window.window : null
    }

    // Whether a left press + move on the item drags it...
    property bool draggable: true
    // How far (px, on screen) a left press must move to become a drag —
    // less, and its release is a click...
    property real dragThreshold: 10
    // When true, even the item lets clicks through to whatever is under
    // it (and so can't be dragged either)...
    property bool clickThrough: false
    // The screen holding the item — starts on the first. Null only while
    // no monitor exists at all (e.g. mid-suspend)...
    property var screen: Quickshell.screens[0]
    // Its name, kept: a gone screen reads as null, so the name is what
    // finds it again when the monitors come back...
    // (a plain value, set only from a live screen: a binding would blank it)...
    property string screenName: ""
    // The item's centre in global coordinates — starts mid first screen;
    // moveTo() overwrites these with plain values...
    property real globalX: screen.x + screen.width / 2
    property real globalY: screen.y + screen.height / 2
    // The window currently showing the item, or null while starting up...
    readonly property var hostWindow: findHost()
    // True from a drag's start (past the threshold) until its release — anything moving the
    // item on its own should hold off meanwhile. Set directly by the drag
    // area, not computed by a binding: a binding chain was still reading
    // true inside the drop handlers...
    property bool dragging: false
    // True while glideTo() is still travelling...
    readonly property bool gliding: chase.running
    // How glideTo() travels, handed in by whoever owns the policy: a step
    // function (see Chase.qml, e.g. a Glide.js wrapper) and its settings...
    property var chaseStep: null
    property var chaseSettings: ({})
    // Edge hold on/off — off, the item hops screens when its centre crosses...
    property bool edgeHold: false
    // A global point pushing the item outside a drag (e.g. the cursor while
    // following), or null. No pointer: glides cross as without edge hold...
    property var pointer: null
    // How far past the edge the pointer must get before the item pops over:
    // the drag pointer, and the handed-in pointer...
    property real dragPopDistance: 35
    property real pointerPopDistance: 100
    // The push right now: which side of the item's screen the pointer is
    // past ("" = none) and by how many px. Read-only from outside...
    property string pushSide: ""
    property real pushAmount: 0
    // Gap between the drag pointer and the item's centre, so a drag
    // doesn't jump — reset by a pop, so the item stays where it popped...
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    // Take the keyboard: the host window asks for it on demand — the
    // compositor hands it over when the window is made and on a click on
    // it, and lets other windows take it by click — the others never: one
    // asking window per item (lore.md L54, L55). Only a window made with
    // it gets the keys unasked: set it before the item opens...
    property bool keyboard: false
    // The screen whose window holds the keyboard — kept still mid-drag,
    // since changing focus ends the drag (lore.md L56)...
    property var keyScreen: null

    // A drag was let go (or cut off) — whoever owns the policy decides
    // what happens next...
    signal dragEnded()
    // A press let go without becoming a drag: "left", "middle" or "right",
    // at (x, y) on the item...
    signal clicked(string button, real x, real y)
    // Any press on the item (any button), as it lands...
    signal pressedOn()
    // The item popped onto another screen, coming in through this side
    // of it ("left", "right", "top", "bottom")...
    signal crossed(string side)

    onScreenChanged: if (screen) screenName = screen.name
    Component.onCompleted: if (screen) screenName = screen.name

    // Monitors removed or added (an unplug; all of them around a suspend):
    // a screen that's gone is swapped for the one with its name, else the
    // first. The item keeps its spot if that's on a screen, else goes to
    // the middle of its new one...
    Connections {
        target: Quickshell
        function onScreensChanged() { root.rescueScreen(); }
    }

    // Edge hold switched off (e.g. a config reload): no push any more...
    onEdgeHoldChanged: if (!edgeHold) clearPush()

    // The item changing size while held (growing flush against an edge,
    // mouse still, or zooming while picked up) is slid back off the edge
    // at once...
    Connections {
        target: root.item
        function onWidthChanged() { root.rehold(); }
        function onHeightChanged() { root.rehold(); }
        function onScaleChanged() { root.rehold(); }
    }

    // A new pointer reading (outside a drag) may push harder or pop...
    onPointerChanged: if (!dragging) {
        if (pointer) pushCheck(pointer, pointerPopDistance);
        else clearPush();
    }

    // Travels the item toward glideTo()'s point. It keeps its own point,
    // not globalX/Y: in a dead zone the item can't follow, but the chase
    // keeps travelling past it, and those steps are skipped quietly...
    Chase {
        id: chase
        step: root.chaseStep
        settings: root.chaseSettings
        // Held at edges only while something is pushing...
        onStepped: (x, y) => {
            const hold = root.edgeHold && root.pointer !== null;
            root.place(x, y, hold, hold && root.pushingOut(root.pointer));
            if (hold) root.pushCheck(root.pointer, root.pointerPopDistance);
        }
    }

    // One click-through window per monitor...
    Variants {
        id: windows
        model: Quickshell.screens

        PanelWindow {
            id: window

            // The screen this window covers, handed in by Variants...
            required property var modelData
            // True only on the window whose screen holds the item...
            readonly property bool isHost: root.screen === modelData
            // Monitor gone mid-drag (unplugged, switched off): its window is
            // destroyed and its drag area may never report the release, so
            // end the drag here — otherwise `dragging` stays true for good...
            Component.onDestruction: if (dragArea.pressed && dragArea.moved) {
                root.dragging = false;
                root.dragEnded();
            }

            // Sees every press, over everything in the window (a text
            // field's too), without taking it: a passive watcher, the press
            // goes on to whatever is under it...
            Item {
                anchors.fill: parent
                z: 1000000
                PointHandler {
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onActiveChanged: if (active) root.pressedOn()
                }
            }

            screen: modelData
            // Cover the whole screen, ignoring space other panels reserve:
            // under a top bar the window starts lower and everything drawn
            // in it is shifted down (lore.md L80)...
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: root.namespace
            WlrLayershell.layer: root.hop.layer
            WlrLayershell.keyboardFocus: root.keyboard && root.keyScreen === modelData
                ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            // Cover the whole screen, but see-through...
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            // Host: only the item catches clicks, unless clickThrough. Not
            // host: nothing does (a zero-size region, lore.md L62). The box
            // is the item as drawn — scaled about its centre — given as
            // numbers: `item:` alone never noticed a scale change, so an
            // item that launched from scale 0 and didn't move stayed
            // click-through (lore.md L74)...
            mask: Region {
                readonly property bool catches: window.isHost && !root.clickThrough
                readonly property real drawnWidth: root.item.width * root.item.scale
                readonly property real drawnHeight: root.item.height * root.item.scale
                x: catches ? root.item.x + (root.item.width - drawnWidth) / 2 : 0
                y: catches ? root.item.y + (root.item.height - drawnHeight) / 2 : 0
                width: catches ? drawnWidth : 0
                height: catches ? drawnHeight : 0
            }

            // Drag catcher under the item. The press keeps this window's
            // pointer for the whole drag, even after the item hops to
            // another window (lore.md L63), so the catcher stays here...
            MouseArea {
                id: dragArea

                // Where the press landed (global px), and whether it became a drag...
                property real pressX: 0
                property real pressY: 0
                property bool moved: false

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                onPressed: mouse => {
                    pressX = window.modelData.x + mouse.x;
                    pressY = window.modelData.y + mouse.y;
                    moved = false;
                }
                // Each step: the pointer in global coordinates. Measured on
                // the screen, not on the item — a gliding item moving under a
                // still pointer is not a drag...
                onPositionChanged: mouse => {
                    const px = window.modelData.x + mouse.x;
                    const py = window.modelData.y + mouse.y;
                    if (!moved && root.draggable && (mouse.buttons & Qt.LeftButton)
                            && Math.hypot(px - pressX, py - pressY) > root.dragThreshold) {
                        moved = true;
                        root.startDrag(px, py);
                    }
                    if (moved) root.dragTo(px, py);
                }
                // Never moved: a click, reported at its spot on the item...
                onReleased: mouse => {
                    if (!moved) root.reportClick(mouse.button, pressX, pressY);
                }
                // A drag released or cancelled: drop the flag first, then
                // report, so whoever handles the drop already sees `dragging` false...
                onPressedChanged: if (!pressed && moved) {
                    root.dragging = false;
                    root.clearPush();
                    root.dragEnded();
                }
            }
        }
    }

    // The keyboard follows the item's screen, except mid-drag...
    // RestoreNone: mid-drag it keeps the last value (the default would put
    // back a plain binding to the screen, which moves with the drag)...
    Binding { target: root; property: "keyScreen"; value: root.screen; when: !root.dragging; restoreMode: Binding.RestoreNone }
    // The item lives in the host window — changing parent is the hop...
    Binding { target: root.item; property: "parent"; value: root.hostWindow ? root.hostWindow.contentItem : null }
    // Global point minus the screen corner = position inside the window,
    // minus half the item's size = centred on the point...
    Binding { target: root.item; property: "x"; value: root.globalX - root.screen.x - root.item.width / 2; when: root.screen !== null }
    Binding { target: root.item; property: "y"; value: root.globalY - root.screen.y - root.item.height / 2; when: root.screen !== null }

    // See onScreensChanged above...
    function rescueScreen() {
        const next = ScreenSpace.stillThere(Quickshell.screens, screen, screenName);
        if (next === screen) return;
        if (next === null) {
            screen = null;
            return;
        }
        stopGlide();
        const onScreen = ScreenSpace.screenAt(Quickshell.screens, globalX, globalY);
        screen = onScreen || next;
        if (!onScreen) {
            globalX = next.x + next.width / 2;
            globalY = next.y + next.height / 2;
        }
    }

    // A left press crossed the threshold at this global point: the drag
    // starts, keeping the gap to the item's centre as it is now (a glide
    // may have moved the item since the press)...
    function startDrag(px, py) {
        stopGlide();
        dragOffsetX = globalX - px;
        dragOffsetY = globalY - py;
        dragging = true;
    }

    // A press let go without dragging, at a global point: report it on the
    // item, wherever the item's window is now...
    function reportClick(button, gx, gy) {
        const p = item.mapFromItem(item.parent, gx - screen.x, gy - screen.y);
        clicked(buttonName(button), p.x, p.y);
    }

    // Jump to a global point, unless no screen covers it. Cancels any glide,
    // so it can't pull the item back...
    function moveTo(x, y) {
        stopGlide();
        // Dead zone (lore.md L25): refuse, stay where we are...
        if (!place(x, y, false)) console.warn(`[MultiScreenSurface] (${x}, ${y}) is on no screen — not moving`);
    }

    // A drag step: the pointer at this global point. The item goes to the
    // pointer plus the grab gap — held at edges, popping once pushed far...
    function dragTo(px, py) {
        stopGlide();
        if (!place(px + dragOffsetX, py + dragOffsetY, edgeHold, pushingOut({ x: px, y: py })))
            console.warn(`[MultiScreenSurface] (${px + dragOffsetX}, ${py + dragOffsetY}) is on no screen — not moving`);
        pushCheck({ x: px, y: py }, dragPopDistance);
    }

    // Travel smoothly to a global point. Calling again mid-glide retargets,
    // keeping the current speed...
    function glideTo(x, y) {
        // Not already gliding, it starts from where the item is...
        chase.chaseTo({ x: globalX, y: globalY }, { x: x, y: y });
    }

    // Where the item is heading: the glide's target while gliding,
    // otherwise where it is...
    function destination() {
        return chase.running ? chase.target : { x: globalX, y: globalY };
    }

    // Halt a glide where it is...
    function stopGlide() {
        chase.stop();
    }

    // Put the item on a global point. With `hold`, first slid back flush
    // against any edge it would poke past into a neighbouring screen —
    // or against every edge, if `everyEdge` (the pointer is out on another
    // screen). False (and no move) in a dead zone...
    function place(x, y, hold, everyEdge) {
        // No monitor at all (mid-suspend): nowhere to go...
        if (!screen) return false;
        if (hold) {
            const held = ScreenSpace.holdAtEdges({ x: x, y: y }, itemSize(), screen, Quickshell.screens, everyEdge);
            x = held.x;
            y = held.y;
        }
        // Ask which monitor holds the point...
        const target = ScreenSpace.screenAt(Quickshell.screens, x, y);
        if (!target) return false;
        globalX = x;
        globalY = y;
        screen = target;
        return true;
    }

    // Re-apply the hold where the item is, if something is holding it.
    // Pushing (pointer out on another screen): every edge holds...
    function rehold() {
        if (!edgeHold || !(dragging || pointer)) return;
        place(globalX, globalY, true, pushAmount > 0);
    }

    // How far the pointer is past the item's screen — counted only while
    // the item sits flush against that edge. Far enough, and on a real
    // screen: pop over...
    function pushCheck(p, popDistance) {
        if (!edgeHold || !screen) return;
        const push = ScreenSpace.pushPast(screen, p);
        if (push.side === "" || !flushAgainst(push.side)) {
            clearPush();
            return;
        }
        const next = ScreenSpace.screenAt(Quickshell.screens, p.x, p.y);
        if (push.amount >= popDistance && next && next !== screen) {
            pop(next, push.side, p);
            return;
        }
        pushSide = push.side;
        pushAmount = push.amount;
    }

    // Move onto `next`: flush against the edge it comes in through, at the
    // same spot along it — or, crossing at a corner, where it wants to be
    // (under the grab point, or the glide's target). A drag carries on
    // from there (no jump); a glide carries on toward its target...
    function pop(next, side, p) {
        const entrySide = ({ left: "right", right: "left", top: "bottom", bottom: "top" })[side];
        const wanted = dragging ? { x: p.x + dragOffsetX, y: p.y + dragOffsetY }
            : chase.running ? chase.target : p;
        const entry = ScreenSpace.popSpot(screen, next, side, { x: globalX, y: globalY }, wanted,
                                          itemSize(), Quickshell.screens);
        screen = next;
        globalX = entry.x;
        globalY = entry.y;
        clearPush();
        if (dragging) {
            dragOffsetX = entry.x - p.x;
            dragOffsetY = entry.y - p.y;
        } else if (chase.running) {
            chase.pos = { x: entry.x, y: entry.y };
        }
        crossed(entrySide);
    }

    // Is this pointer outside the item's screen?
    function pushingOut(p) {
        return ScreenSpace.pushPast(screen, p).amount > 0;
    }

    // No push...
    function clearPush() {
        pushSide = "";
        pushAmount = 0;
    }

    // Is the item's box touching this side of its screen (within half a px)?
    function flushAgainst(side) {
        const hw = itemSize().width / 2;
        const hh = itemSize().height / 2;
        if (side === "left") return globalX - hw <= screen.x + 0.5;
        if (side === "right") return globalX + hw >= screen.x + screen.width - 0.5;
        if (side === "top") return globalY - hh <= screen.y + 0.5;
        return globalY + hh >= screen.y + screen.height - 0.5;
    }

    // The item's size as you see it — scaled (e.g. zoomed while held), so
    // holding it flush leaves nothing poking past the edge...
    function itemSize() {
        return { width: item.width * item.scale, height: item.height * item.scale };
    }

    // Qt.LeftButton → "left"...
    function buttonName(button) {
        if (button === Qt.MiddleButton) return "middle";
        return button === Qt.RightButton ? "right" : "left";
    }

    // The window flagged as host, or null before the windows exist...
    function findHost() {
        for (const w of windows.instances) {
            if (w.isHost) return w;
        }
        return null;
    }
}
