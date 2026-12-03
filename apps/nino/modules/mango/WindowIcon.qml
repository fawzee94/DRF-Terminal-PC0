import QtQuick
import "Mango.js" as Mango

// One window as its app's icon, centred in its box (an item view: Nino
// makes one per window). Focused: accent outline. Urgent: fades in and
// out. Hidden scratchpad / hidden tag-0 window: faded. Double-left focuses
// it (a hidden one comes up on Nino's screen), middle closes it.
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

    opacity: Mango.isDimmed(window) ? 0.4 : 1

    // The focused window: an accent outline...
    Rectangle {
        visible: root.window.focused
        anchors.centerIn: parent
        width: Math.min(root.width, root.height) * 0.92
        height: width
        color: "transparent"
        border.color: root.theme.accent
        border.width: Math.max(1, width * 0.06)
        radius: width * 0.15
    }
    AppIcon {
        id: icon
        anchors.centerIn: parent
        size: Math.min(root.width, root.height)
        app: root.window.app
        theme: root.theme

        // Urgent: fades in and out until mango clears it...
        SequentialAnimation on opacity {
            running: root.window.urgent
            loops: Animation.Infinite
            NumberAnimation { to: 0.2; duration: 400 }
            NumberAnimation { to: 1; duration: 400 }
            onRunningChanged: if (!running) icon.opacity = 1
        }
    }

    // Nino hands over the clicks listed in module.json's "taps"...
    function tap(gesture, x, y) {
        const windows = services.windows;
        if (!windows || window.id === -1) return;
        if (gesture === "doubleLeft") windows.focusWindow(window, services.screen ? services.screen.name : "");
        else if (gesture === "middle") windows.closeWindow(window.id);
    }
}
