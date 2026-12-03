import QtQuick

// The idle icon on Nino: a lock normally, an open lock in accent while
// awake (no lock or suspend on idle). Left click toggles awake. Dimmed
// when another Nino is in charge of idle (the click does nothing).
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    required property var services

    // The shared service, or null while it isn't running...
    readonly property var service: services.idle
    readonly property bool awake: service !== null && service.awake

    Text {
        anchors.fill: parent
        text: root.awake ? root.options.awakeGlyph : root.options.glyph
        color: root.awake ? root.theme.accent : root.theme.foreground
        opacity: root.service !== null && root.service.inCharge ? 1 : 0.35
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }

    // Nino calls this for the gestures listed in module.json "taps"...
    function tap(gesture) {
        if (gesture === "left" && service) service.toggleAwake();
    }
}
