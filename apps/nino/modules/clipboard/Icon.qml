import QtQuick

// The clipboard's icon on Nino. Nino opens the history card on right
// click (module.json card); no clicks of its own.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index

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
