import QtQuick
import Quickshell
import Quickshell.Wayland

// While a popup (a menu) is open: a see-through layer over every screen
// that catches clicks outside it, so a click elsewhere closes the menu
// (the click is used up). Holes let the popups and Nino take the pointer
// as usual. The pointer over the layer stays off other windows, so a
// focus-follows-mouse compositor leaves the popup its keyboard.
Scope {
    id: root

    // Shown while true...
    property bool active: false
    // Boxes the pointer passes through (global px, top-left corner):
    // [{ x, y, width, height }]...
    property var holes: []

    // A click (any button) outside the holes...
    signal clicked()

    Variants {
        model: root.active ? Quickshell.screens : []
        PanelWindow {
            id: window
            required property var modelData
            screen: modelData
            // Over everything, whole screen, no keyboard...
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "nino-popup-catcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            // The whole screen minus the holes (each hole subtracts)...
            mask: Region {
                width: window.width
                height: window.height
                regions: holeRegions.instances
            }
            Variants {
                id: holeRegions
                model: root.holes
                Region {
                    required property var modelData
                    x: modelData.x - window.modelData.x
                    y: modelData.y - window.modelData.y
                    width: modelData.width
                    height: modelData.height
                    intersection: Intersection.Subtract
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: root.clicked()
            }
        }
    }
}
