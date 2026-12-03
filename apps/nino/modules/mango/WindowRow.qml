import QtQuick
import "Mango.js" as Mango
import "../../lib"

// One window as a row: its app's icon at the start, then its title (or the
// app when the title is empty or a path) — an item view, usually a full
// row. A long title scrolls while hovered, frozen to what it was when the
// hover began so a title that keeps changing can be read to its end.
// Focused: accent text. Urgent: fades. Hidden scratchpad / tag 0: faded.
// Double-left focuses it, middle closes it.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    // ...its "uses": { windows, mango, screen } (a service may be null)...
    required property var services
    // ...and its window (WindowItems.qml)...
    required property var item

    readonly property var window: item || ({ id: -1, app: "", title: "", tags: [], focused: false, urgent: false, visible: true, scratchpad: false })
    // The title as it was when the hover began...
    property string frozenText: ""

    opacity: Mango.isDimmed(window) ? 0.4 : 1

    Item {
        id: content
        anchors.fill: parent

        AppIcon {
            id: icon
            size: root.height
            app: root.window.app
            theme: root.theme
        }
        ScrollingText {
            x: icon.size
            width: root.width - icon.size - icon.size * 0.2
            height: root.height
            text: hover.containsMouse ? root.frozenText : Mango.windowText(root.window)
            active: hover.containsMouse
            settings: root.theme.textScroll
            color: root.window.focused ? root.theme.accent : root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.height * 0.55
            verticalAlignment: Text.AlignVCenter
        }

        // Urgent: fades in and out until mango clears it...
        SequentialAnimation on opacity {
            running: root.window.urgent
            loops: Animation.Infinite
            NumberAnimation { to: 0.2; duration: 400 }
            NumberAnimation { to: 1; duration: 400 }
            onRunningChanged: if (!running) content.opacity = 1
        }
    }

    // Hover only: presses stay Nino's (drag, taps)...
    MouseArea {
        id: hover
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        // A new hover freezes the title it starts on...
        onContainsMouseChanged: if (containsMouse) root.frozenText = Mango.windowText(root.window)
    }

    // Nino hands over the clicks listed in module.json's "taps"...
    function tap(gesture, x, y) {
        const windows = services.windows;
        if (!windows || window.id === -1) return;
        if (gesture === "doubleLeft") windows.focusWindow(window, services.screen ? services.screen.name : "");
        else if (gesture === "middle") windows.closeWindow(window.id);
    }
}
