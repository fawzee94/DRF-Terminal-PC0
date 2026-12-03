import QtQuick
import Quickshell

// The time as text, as big as its box allows.
Item {
    id: root

    // Handed in by Nino (the module contract) — every view declares all four...
    required property var cells
    required property var options
    required property var theme
    required property int index

    // The system clock, ticking each second only if the format shows seconds...
    SystemClock {
        id: clock
        precision: root.options.format.indexOf("s") !== -1 ? SystemClock.Seconds : SystemClock.Minutes
    }

    Text {
        // The whole box — spacing is the grid's job (cellGap, modulesPadding)...
        anchors.fill: parent
        text: Qt.formatDateTime(clock.date, root.options.format)
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        // Start huge and let Qt shrink the text until it fits the box...
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }
}
