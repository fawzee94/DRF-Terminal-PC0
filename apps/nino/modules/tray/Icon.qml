import QtQuick
import Quickshell.Services.SystemTray

// One tray app as its icon, centred in its box (an item view: Nino makes
// one per app). No icon: the first letter of its name. Asking for
// attention: an accent ring. Left: its menu (none: main action), middle:
// second action, right: main action. Main action isn't asked first:
// AppIndicator apps lack it and Quickshell hides the failure.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    // ...its "uses": { tray } (may be null)...
    required property var services
    // ...and its app (a SystemTrayItem, from TrayItems.qml)...
    required property var item

    readonly property real size: Math.min(width, height)
    readonly property string name: item ? (item.title || item.id) : ""

    // Asking for attention: an accent ring...
    Rectangle {
        visible: root.item !== null && root.item.status === Status.NeedsAttention
        anchors.centerIn: parent
        width: root.size * 0.92
        height: width
        color: "transparent"
        border.color: root.theme.accent
        border.width: Math.max(1, width * 0.06)
        radius: width * 0.15
    }
    Image {
        id: picture
        anchors.centerIn: parent
        width: root.size * 0.7
        height: width
        visible: status === Image.Ready
        source: root.item ? root.item.icon : ""
        sourceSize.width: width * 2
        sourceSize.height: height * 2
        fillMode: Image.PreserveAspectFit
    }
    // No icon (none given, or it failed to load): the first letter...
    Text {
        anchors.centerIn: parent
        width: root.size * 0.7
        height: width
        visible: picture.status !== Image.Ready
        text: root.name.charAt(0).toUpperCase()
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }

    // Nino hands over the clicks listed in module.json's "taps"...
    function tap(gesture, x, y) {
        if (!item) return;
        if (gesture === "left" && item.hasMenu) {
            if (services.tray) services.tray.openMenu(item);
        }
        else if (gesture === "left" || gesture === "right") item.activate();
        else if (gesture === "middle") item.secondaryActivate();
    }
}
