import QtQuick

// The notes' icon on Nino. Nino opens the notes list card on right click
// (module.json card); no clicks of its own. It uses the notes service so
// its config entry's options (the folder) reach it.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    required property var services

    Text {
        anchors.fill: parent
        text: root.options.glyph
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }
}
