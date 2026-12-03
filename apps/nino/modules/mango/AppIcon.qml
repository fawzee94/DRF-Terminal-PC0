import QtQuick
import Quickshell

// An app's icon from its desktop entry, or its first letter in the theme
// font when it has none. Square, `size` px.
Item {
    id: box

    property real size
    property string app
    property var theme

    // Entries load a moment after start: reading the list re-runs this then...
    readonly property var desktopEntry: DesktopEntries.applications.values.length >= 0 ? DesktopEntries.heuristicLookup(app) : null
    // "" when the theme has no such icon (check: true)...
    readonly property string path: desktopEntry && desktopEntry.icon !== "" ? Quickshell.iconPath(desktopEntry.icon, true) : ""

    width: size
    height: size

    Image {
        anchors.fill: parent
        anchors.margins: box.size * 0.15
        visible: box.path !== ""
        source: box.path
        sourceSize.width: width * 2
        sourceSize.height: height * 2
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }
    Text {
        anchors.fill: parent
        anchors.margins: box.size * 0.15
        visible: box.path === ""
        text: box.app.charAt(0).toUpperCase()
        color: box.theme.foreground
        font.family: box.theme.font.family
        font.styleName: box.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }
}
