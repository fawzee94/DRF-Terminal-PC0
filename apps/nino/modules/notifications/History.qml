import QtQuick
import QtQuick.Shapes
import "../../lib/FramePath.js" as FramePath

// The notification history card: one framed Box per notification, newest
// first, each looking exactly like its popup. Hovering a box opens a gap
// in its frame with its buttons (✕ delete), like a card's ● ▼. The frame
// is accent while unread, foreground once read. Left click runs the
// default action (read, unless a choice waits) or the app button clicked
// (that choice: read); middle click or ✕ deletes it, right click does
// nothing. The card's own buttons: clear all, do not disturb. While it's
// open no popups show.
Item {
    id: root

    // The card contract: theme and the service...
    required property var theme
    required property var services

    readonly property var service: services.notifications
    // A box keeps a popup's proportions (220 × 90) across the list's width...
    readonly property real boxHeight: list.width * popupHeight / popupWidth

    // A popup card's size and frame (px; contextCards.frame in the author's
    // config) — a box scales them from its own height...
    readonly property real popupWidth: 220
    readonly property real popupHeight: 90
    readonly property var popupFrame: ({ radius: 8, inset: 3, bottomInset: 6, width: 1, buttonSize: 12 })

    // Open: the service holds popups until this card goes...
    onServiceChanged: if (service) service.setHistoryOpen(true)
    Component.onCompleted: if (service) service.setHistoryOpen(true)
    Component.onDestruction: if (service) service.setHistoryOpen(false)

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        spacing: root.boxHeight / 15
        // No mouse flicking (card clicks rule); the wheel still scrolls...
        acceptedButtons: Qt.NoButton
        model: root.service ? root.service.history : []
        delegate: Item {
            id: entry

            required property var modelData
            // This box's scale against a popup card, and its frame in px...
            readonly property real zoom: height / root.popupHeight
            readonly property real line: root.popupFrame.width * zoom
            readonly property real inset: root.popupFrame.inset * zoom
            readonly property real bottomInset: root.popupFrame.bottomInset * zoom
            readonly property real buttonSize: root.popupFrame.buttonSize * zoom
            // Inside the frame, as a popup card's view sits inside its card...
            readonly property real pad: inset + line + inset

            width: ListView.view.width
            height: root.boxHeight

            HoverHandler { id: hover }

            // The frame line; hovered, a gap opens for the buttons...
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    // Unread: accent; read: foreground...
                    strokeColor: entry.modelData.read ? root.theme.foreground : root.theme.accent
                    strokeWidth: entry.line
                    fillColor: "transparent"
                    PathSvg {
                        path: FramePath.framePath(entry.width, entry.height, root.popupFrame.radius * entry.zoom,
                            entry.inset + entry.line / 2, entry.bottomInset + entry.line / 2,
                            hover.hovered ? buttons.width + entry.buttonSize / 2 : 0)
                    }
                }
            }

            Box {
                id: box
                x: entry.pad
                y: entry.pad
                width: entry.width - 2 * entry.pad
                height: entry.height - entry.pad - entry.inset - entry.bottomInset - entry.buttonSize / 2
                record: entry.modelData
                theme: root.theme
            }

            // The box's buttons, centred on the bottom line, while hovered...
            Row {
                id: buttons
                visible: hover.hovered
                anchors.horizontalCenter: parent.horizontalCenter
                y: entry.height - entry.bottomInset - entry.line / 2 - height / 2
                Text {
                    id: remove
                    text: "✕"
                    color: root.theme.foreground
                    font.family: root.theme.font.family
                    font.styleName: root.theme.font.styleName
                    font.pixelSize: entry.buttonSize
                }
            }

            // Is (x, y) in this box on its ✕ (only there while hovered)?
            function onRemove(x, y) {
                const p = remove.mapFromItem(entry, x, y);
                return buttons.visible && p.x >= 0 && p.y >= 0 && p.x < remove.width && p.y < remove.height;
            }

            // The action button at (x, y) in this box, or ""...
            function actionAt(x, y) {
                const p = box.mapFromItem(entry, x, y);
                return box.actionAt(p.x, p.y);
            }
        }
    }

    // Nothing kept: say so...
    Text {
        visible: list.count === 0
        anchors.centerIn: parent
        text: "No notifications"
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        font.pixelSize: root.boxHeight / 7
    }

    // Nino hands every click on the card here (card clicks rule)...
    function tap(gesture, x, y) {
        if (!service || gesture === "right") return;
        const i = list.indexAt(x + list.contentX, y + list.contentY);
        if (i < 0) return;
        const entry = list.itemAtIndex(i);
        const p = entry.mapFromItem(root, x, y);
        const id = entry.modelData.id;
        // Middle, or left on ✕: deleted...
        if (gesture === "middle" || entry.onRemove(p.x, p.y)) {
            service.dismiss(id);
            return;
        }
        // Left: an app's button, else the default action (the service reads it)...
        service.leftClick(id, entry.actionAt(p.x, p.y));
    }

    // The card's own buttons (module.json)...
    function button(name) {
        if (!service) return;
        if (name === "clear") service.clearAll();
        else if (name === "dnd") service.toggleDnd();
    }
}
