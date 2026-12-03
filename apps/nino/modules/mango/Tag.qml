import QtQuick
import "Mango.js" as Mango

// One tag as a mark, centred in its box (an item view: Nino makes one per
// tag): active in accent, occupied filled, empty outlined, urgent pulsing.
// Dots or numbers. Left click switches to it (tag 0: shows / hides it).
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    // ...its "uses": { mango, windows, screen } (a service may be null)...
    required property var services
    // ...and its tag (TagItems.qml): { monitor, tag }...
    required property var item

    readonly property var mango: services.mango
    readonly property var tag: item ? item.tag : ({ index: 0, active: false, urgent: false, clients: 0 })
    readonly property real markSize: Math.min(width, height) * 0.7

    Item {
        id: mark
        anchors.centerIn: parent
        width: root.markSize
        height: root.markSize

        // Dots: a filled or outlined circle...
        Rectangle {
            visible: root.options.style === "dots"
            anchors.fill: parent
            radius: width / 2
            color: root.tag.active ? root.theme.accent : root.tag.clients > 0 ? root.theme.foreground : "transparent"
            border.color: root.tag.active ? root.theme.accent : root.theme.foreground
            border.width: width * 0.12
        }
        // Numbers: the tag's number, faded when empty...
        Text {
            visible: root.options.style === "numbers"
            anchors.fill: parent
            text: root.tag.index
            color: root.tag.active ? root.theme.accent : root.theme.foreground
            opacity: root.tag.active || root.tag.clients > 0 ? 1 : 0.4
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 1000
            fontSizeMode: Text.Fit
            minimumPixelSize: 4
        }

        // Urgent: fades in and out until mango clears it...
        SequentialAnimation on opacity {
            running: root.tag.urgent
            loops: Animation.Infinite
            NumberAnimation { to: 0.2; duration: 400 }
            NumberAnimation { to: 1; duration: 400 }
            // Back to fully shown once it stops...
            onRunningChanged: if (!running) mark.opacity = 1
        }
    }

    // Nino hands over the left click listed in module.json's "taps"...
    function tap(gesture, x, y) {
        if (gesture !== "left" || !mango || !item) return;
        if (tag.index === 0) mango.toggleSpecialTag(item.monitor);
        else mango.switchTag(item.monitor, tag.index);
    }
}
