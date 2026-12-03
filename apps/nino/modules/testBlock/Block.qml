import QtQuick

// A test block: a coloured tile showing its place in the modules list.
Rectangle {
    id: root

    // Handed in by Nino (the module contract) — every view declares all four...
    required property var cells
    required property var options
    required property var theme
    required property int index
    // ...plus its "uses": { ticker, cursor } (a service may be null)...
    required property var services

    // A different fill per list position, so neighbours are easy to tell apart...
    readonly property var fills: ["#d65d0e", "#458588", "#98971a", "#b16286", "#689d6a", "#d79921"]
    // Toggled by taps, to see clicks arrive: left outlines, right marks R...
    property bool outlined: false
    property bool marked: false

    color: fills[(index - 1) % fills.length]
    // Corners and text scale with the box, never fixed pixels...
    radius: Math.min(width, height) * 0.15
    // Accent only for toggled-on states (module rule)...
    border.color: root.theme.accent
    border.width: outlined ? Math.min(width, height) * 0.08 : 0

    Text {
        anchors.centerIn: parent
        text: root.marked ? root.index + "R" : root.index
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        font.pixelSize: Math.min(root.width, root.height) * 0.5
    }

    // Nino hands over a click listed in module.json's "taps"...
    function tap(gesture) {
        if (gesture === "left") outlined = !outlined;
        if (gesture === "right") marked = !marked;
        if (gesture === "middle" && root.services.ticker) root.services.ticker.openMenu();
    }

    // The shared ticker's seconds, small in a corner...
    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.radius / 2
        text: root.services.ticker ? root.services.ticker.seconds : "–"
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.pixelSize: Math.min(root.width, root.height) * 0.25
    }
}
