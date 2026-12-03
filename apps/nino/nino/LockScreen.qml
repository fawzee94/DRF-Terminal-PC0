import QtQuick

// One screen of the lock: its wallpaper (black if none) and, on the
// card's screen, the tarot card. Reports input during grace; everything
// else is the card's.
Item {
    id: root

    // The image file to show ("" = black)...
    property string wallpaper: ""
    // True on the one screen that shows the card...
    property bool withCard: false
    // Handed down from the lock to the card...
    property bool inGrace: false
    property bool busy: false
    property int wrongCount: 0
    property string errorText: ""
    property int typed: 0
    property bool capsOn: false

    // A key or a pointer move during grace...
    signal graceBroken()
    // A key on this screen (the lock decides what it does)...
    signal keyPressed(var event)
    // Any pointer move (wakes the screens, restarts their off timer)...
    signal activity()

    // How far (px) the pointer must move to count: the first position a
    // surface gets is where the pointer already was, not a move...
    readonly property real moveThreshold: 8

    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    Image {
        anchors.fill: parent
        source: root.wallpaper === "" ? "" : "file://" + root.wallpaper
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        // Decoded at screen size, not the file's (memory)...
        sourceSize: Qt.size(root.width, root.height)
    }

    // Pointer moves: activity always, and a real move ends grace...
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        property point start: Qt.point(-1, -1)
        onPositionChanged: mouse => {
            root.activity();
            if (!root.inGrace) return;
            if (start.x < 0) start = Qt.point(mouse.x, mouse.y);
            else if (Math.hypot(mouse.x - start.x, mouse.y - start.y) > root.moveThreshold) root.graceBroken();
        }
    }

    // Every screen takes keys: Mango gives the keyboard to whichever lock
    // window it likes (after a suspend, often not the card's), so keys from
    // any screen go up to the lock...
    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            root.keyPressed(event);
            event.accepted = true;
        }
    }

    Loader {
        anchors.centerIn: parent
        active: root.withCard
        // Tall tarot shape (2:3), half the screen at most...
        height: Math.min(root.height * 0.5, 520)
        width: height * 2 / 3
        sourceComponent: LockCard {
            busy: root.busy
            wrongCount: root.wrongCount
            errorText: root.errorText
            typed: root.typed
            capsOn: root.capsOn
        }
    }
}
