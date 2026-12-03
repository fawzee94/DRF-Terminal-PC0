import QtQuick

// The notifications' icon on Nino: a bell (bell off during do not
// disturb) with the unread count in its corner, all in accent while
// anything is unread. Middle click toggles do
// not disturb; Nino opens the history card on right click (module.json).
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    required property var services

    // The shared service, or null while it isn't running...
    readonly property var service: services.notifications
    readonly property int unread: service ? service.unread : 0
    // Unread: the whole icon says so...
    readonly property color colour: unread > 0 ? theme.accent : theme.foreground

    Text {
        anchors.fill: parent
        text: root.service && root.service.dnd ? root.options.dndGlyph : root.options.glyph
        color: root.colour
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }

    // The unread count, top right, a third of the box high...
    Text {
        visible: root.unread > 0
        anchors.right: parent.right
        anchors.top: parent.top
        text: root.unread > 99 ? "99+" : root.unread
        color: root.colour
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        font.pixelSize: Math.max(4, parent.height / 3)
    }

    // Nino calls this for the gestures listed in module.json "taps"...
    function tap(gesture) {
        if (gesture === "middle" && service) service.toggleDnd();
    }
}
