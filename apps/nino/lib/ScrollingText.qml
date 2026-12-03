import QtQuick
import "TextScroll.js" as TextScroll

// One line of text that ends in "…" when it doesn't fit. While `active`
// (hovered, selected) it pauses, glides to its end, pauses, jumps back to
// the start, and repeats. Text that fits never moves.
// Reusable: handed everything, no project config.
Item {
    id: root

    property string text: ""
    // Hovered or selected: overflowing text scrolls only while true...
    property bool active: false
    // { speed: text heights per second, pauseMs } — speed 0 never scrolls...
    property var settings: ({ speed: 0, pauseMs: 0 })
    // The look, shared by both texts below...
    property color color: "black"
    property font font
    property int horizontalAlignment: Text.AlignLeft
    property int verticalAlignment: Text.AlignTop
    // Glide time to the end (0 = nothing to scroll)...
    readonly property int glideMs: TextScroll.glideMs(strip.implicitWidth, width, font.pixelSize, settings ? settings.speed : 0)
    readonly property bool scrolling: active && glideMs > 0

    // Anything sliding past the box's edge is hidden...
    clip: true

    // A new text, size or font moves the end: start over from the start...
    onTextChanged: restart()
    onGlideMsChanged: restart()

    // Two texts that never change their width or cut: Qt can miss a relayout
    // when one text switches both at once (lore.md L82)...
    // At rest: box width, cut with "…", aligned as asked...
    Text {
        visible: !root.scrolling
        width: root.width
        height: root.height
        text: root.text
        elide: Text.ElideRight
        color: root.color
        font: root.font
        horizontalAlignment: root.horizontalAlignment
        verticalAlignment: root.verticalAlignment
    }
    // Scrolling: the full line, slid by x...
    Text {
        id: strip
        visible: root.scrolling
        height: root.height
        text: root.text
        color: root.color
        font: root.font
        verticalAlignment: root.verticalAlignment
    }

    // pause → glide to the end → pause → jump back, forever while scrolling...
    SequentialAnimation {
        id: loop
        running: root.scrolling
        loops: Animation.Infinite
        PauseAnimation { duration: root.pauseMs() }
        NumberAnimation { target: strip; property: "x"; to: root.width - strip.implicitWidth; duration: root.glideMs }
        PauseAnimation { duration: root.pauseMs() }
        PropertyAction { target: strip; property: "x"; value: 0 }
        // Stopped mid-glide (no longer active): back to rest at once...
        onRunningChanged: if (!running) strip.x = 0
    }

    // ---- Helpers ----

    function pauseMs() {
        return settings ? Math.max(0, settings.pauseMs) : 0;
    }

    // Back to the start; a running loop begins again with fresh values...
    function restart() {
        strip.x = 0;
        if (loop.running) loop.restart();
    }
}
