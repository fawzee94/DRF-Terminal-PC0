import QtQuick
import Quickshell
import Quickshell.Wayland
import "Wallpaper.js" as Wallpaper

// One screen's wallpaper window: behind everything, click-through, black
// where there's nothing to show. Two slots take turns: a new file loads
// into the free one, fades in once ready, then the old one is destroyed
// (never just hidden — a hidden one keeps its decoded image).
PanelWindow {
    id: root

    // The screen (from Variants) and the service it reads from — handed in...
    required property var modelData
    required property var service

    readonly property string name: modelData.name
    readonly property var shown: service.state ? Wallpaper.shownFor(service.state, name) : null
    // Nothing until the service has checked the folders once...
    readonly property string file: shown && service.checked ? shown.file : ""
    readonly property string fit: shown ? shown.fit : "crop"
    readonly property int everyMs: shown ? Wallpaper.everyMs(shown.every) : 0

    // Which slot is fully shown (0 / 1), and the one coming in (−1 = none)...
    property int front: 0
    property int incoming: -1
    readonly property var slots: [slotA, slotB]

    screen: modelData
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "nino-wallpaper"
    // Full screen even beside bars (lore.md L80)...
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "black"
    // An empty region: clicks go through...
    mask: Region {}

    onFileChanged: {
        show(file);
        if (cycle.running) cycle.restart();
    }
    Component.onCompleted: show(file)

    // A new file: into the free slot, faded in once it says it's ready.
    // One already coming in is settled first, so never more than two live...
    function show(path) {
        if (incoming !== -1) settleIncoming();
        if (path === "") {
            drop(front);
            return;
        }
        incoming = 1 - front;
        const slot = slots[incoming];
        slot.opacity = 0;
        slot.z = 1;
        slots[front].z = 0;
        slot.setSource("Layer.qml", { file: path });
    }

    // A file still coming in when the next arrives: one already fading
    // takes the front at once; one still loading is simply dropped...
    function settleIncoming() {
        fade.stop();
        if (slots[incoming].opacity > 0) {
            slots[incoming].opacity = 1;
            drop(front);
            front = incoming;
        } else {
            drop(incoming);
        }
        incoming = -1;
    }

    // The incoming layer has something to show: fade it in...
    function startFade() {
        fade.target = slots[incoming];
        fade.duration = service.fadeMs;
        fade.start();
    }

    // The fade is over: the old layer goes for good...
    function fadeDone() {
        drop(front);
        front = incoming;
        incoming = -1;
    }

    // A slot's new layer: follows the fit, fades in once ready — at once
    // if it was ready already while being made...
    function hookUp(layer, index) {
        layer.fit = Qt.binding(() => root.fit);
        if (layer.told && incoming === index) startFade();
        else layer.ready.connect(() => { if (root.incoming === index) root.startFade(); });
    }

    // Destroy a slot's layer...
    function drop(index) {
        slots[index].source = "";
    }

    Loader {
        id: slotA
        anchors.fill: parent
        onLoaded: root.hookUp(item, 0)
    }
    Loader {
        id: slotB
        anchors.fill: parent
        onLoaded: root.hookUp(item, 1)
    }

    NumberAnimation {
        id: fade
        property: "opacity"
        from: 0
        to: 1
        onFinished: root.fadeDone()
    }

    // This screen's timer. While synced only the service's lead screen
    // ticks, for everyone...
    Timer {
        id: cycle
        interval: Math.max(1, root.everyMs)
        repeat: true
        running: root.shown !== null && root.everyMs > 0 && !root.service.state.paused
            && (!root.service.state.sync || root.name === root.service.leadScreen)
        onTriggered: root.service.next(root.name)
    }
}
