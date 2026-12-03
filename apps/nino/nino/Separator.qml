import QtQuick

// A separator in the module grid, drawn by Nino. A row with style
// "line": a short line in the middle of its row (a placeholder until the
// ornaments). Everything else (blank row, cell) draws nothing — the gap
// is the separator.
Item {
    // Handed in by ModuleHost...
    required property var entry
    required property var theme

    Rectangle {
        visible: parent.entry.separator === "row" && parent.entry.style === "line"
        anchors.centerIn: parent
        // A share of the row's width, thin, sized from the box (no fixed px)...
        width: parent.width * 0.6
        height: Math.max(1, parent.height * 0.06)
        color: parent.theme.foreground
    }
}
