import QtQuick

// A test service: counts seconds from when it's made, and says in the log
// when it's made and destroyed — to watch module services share and stop.
Item {
    id: root

    // Seconds since this service was made...
    property int seconds: 0

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.seconds++
    }

    Component.onCompleted: console.log("[testBlock] ticker created")
    Component.onDestruction: console.log(`[testBlock] ticker destroyed at ${seconds} s`)
}
