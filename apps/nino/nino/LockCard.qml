import QtQuick
import Quickshell
import "../config"
import "../lib/FontChoice.js" as FontChoice

// The lock's tarot card: Nino's card look (background, accent frame
// with the states' symbol), the clock and date on top, the password's
// dots below, CAPS while Caps Lock is on, the symbol flashing red on a
// wrong password. Only shows: the keys are the lock's (any screen's
// keys feed the password, whichever window has the keyboard). Sized
// from its box.
Item {
    id: root

    // A check is running, or the lock is going away (the symbol pulses)...
    property bool busy: false
    // Bumped on every wrong password...
    property int wrongCount: 0
    property string errorText: ""
    // How many characters are typed, and Caps Lock...
    property int typed: 0
    property bool capsOn: false

    readonly property var look: ConfigLoader.data.contextCards
    readonly property color wrongColor: "#ff5f5f"
    // The font: config's file loaded, or its family name...
    readonly property string fontUrl: FontChoice.fileUrl(ConfigLoader.data.font, Quickshell.env("HOME"))
    readonly property string fontFamily: fontUrl === "" ? ConfigLoader.data.font
        : fontFile.status === FontLoader.Ready ? fontFile.name : ""

    onWrongCountChanged: flash.restart()

    FontLoader {
        id: fontFile
        source: root.fontUrl
    }

    Rectangle {
        anchors.fill: parent
        color: ConfigLoader.data.background
        radius: root.look.radius
    }

    // Nino's own card frame, scaled to this big card: inset from the
    // edge, a gap at the bottom for the states' symbol (config
    // stateDefaults.frame.symbol)...
    readonly property real frameInset: width * 0.045
    readonly property real symbolSize: height * 0.28
    // The symbol's ink (not its text box, which has room above and below)...
    readonly property rect symbolInk: symbolMetrics.tightBoundingRect
    // Its lowest ink 10 px above the card's bottom edge...
    readonly property real symbolBottomGap: 10
    // The frame's bottom line runs through the ink's middle...
    readonly property real frameBottomInset: symbolBottomGap + symbolInk.height / 2 - frame.lineWidth / 2

    TextMetrics {
        id: symbolMetrics
        text: symbol.text
        font: symbol.font
    }

    CardFrame {
        id: frame
        radius: root.look.radius
        lineWidth: Math.max(1, root.height * 0.003)
        color: ConfigLoader.data.accent
        inset: root.frameInset
        bottomInset: root.frameBottomInset
        gap: root.symbolInk.width + root.symbolSize * 0.25
    }

    // The symbol, centred on the bottom line: it alone flashes red on a
    // wrong password and pulses while one is checked...
    Text {
        id: symbol
        text: ConfigLoader.data.stateDefaults.frame.symbol
        color: ConfigLoader.data.accent
        font.family: root.fontFamily
        font.pixelSize: root.symbolSize
        anchors.horizontalCenter: parent.horizontalCenter
        // Ink bottom (baseline + the ink's bottom below it) at the gap...
        y: root.height - root.symbolBottomGap - (baselineOffset + root.symbolInk.y + root.symbolInk.height)

        // Pulses while the password is being checked (a wrong one takes
        // ~2 s, PAM's delay); back to full when it's done...
        SequentialAnimation on opacity {
            running: root.busy
            loops: Animation.Infinite
            NumberAnimation { to: 0.2; duration: 450; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) symbol.opacity = 1
        }
    }

    // The symbol: accent → red → accent on a wrong password...
    SequentialAnimation {
        id: flash
        ColorAnimation { target: symbol; property: "color"; to: root.wrongColor; duration: 80 }
        PauseAnimation { duration: 400 }
        ColorAnimation { target: symbol; property: "color"; to: ConfigLoader.data.accent; duration: 300 }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.14
        spacing: root.height * 0.02

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: ConfigLoader.data.foreground
            font.family: root.fontFamily
            font.pixelSize: root.height * 0.16
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "ddd, d MMM")
            color: ConfigLoader.data.foreground
            font.family: root.fontFamily
            font.pixelSize: root.height * 0.05
        }
    }

    // The password field: a line under dots...
    Item {
        id: fieldBox
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.62
        width: root.width * 0.7
        height: root.height * 0.08

        // One dot per typed character (the password itself is the lock's)...
        Text {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: "•".repeat(root.typed)
            color: ConfigLoader.data.foreground
            font.pixelSize: parent.height * 0.6
            elide: Text.ElideLeft
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(1, root.look.frame.width)
            color: ConfigLoader.data.foreground
            opacity: 0.4
        }
    }

    // Under the field: the check's problem, else CAPS, else nothing...
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: fieldBox.bottom
        anchors.topMargin: root.height * 0.03
        width: root.width * 0.8
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.errorText !== "" ? root.errorText : root.capsOn ? "CAPS" : ""
        color: root.errorText !== "" ? root.wrongColor : ConfigLoader.data.foreground
        font.family: root.fontFamily
        font.pixelSize: root.height * 0.035
    }
}
