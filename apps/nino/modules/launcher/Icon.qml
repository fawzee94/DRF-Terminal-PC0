import QtQuick

// The launcher's icon on Nino: a magnifying glass. Nino opens the
// launcher card on left click (every card's default opener).
Item {
    id: root

    // Handed in by Nino (the module contract) — every view declares all four...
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
        // Fit: as big as the box allows...
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }
}
