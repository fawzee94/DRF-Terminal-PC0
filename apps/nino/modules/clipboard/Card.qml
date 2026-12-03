import QtQuick
import "Clipboard.js" as Clipboard
import "../../lib"

// The clipboard card: the history newest first, a filter field at the
// bottom. ↑ ↓ or hover select, Enter or a click copies and closes; Esc
// (Nino's card) closes.
Item {
    id: root

    // Handed in by Nino (the card contract)...
    required property var theme
    required property var services
    // The history service; null until Nino has made it...
    readonly property var history: services.history
    readonly property bool loaded: history !== null && history.loaded
    // The entries matching what's typed...
    readonly property var shown: loaded ? history.entries.filter(e => Clipboard.matches(e, input.text)) : []
    // The selected row (−1: none, when nothing's shown)...
    property int selected: shown.length > 0 ? 0 : -1
    // Sizes from the card's own box...
    readonly property real rowHeight: Math.round(height / 15)
    readonly property real gap: Math.round(rowHeight / 4)
    // Is this card's window the one with the keyboard? The card is moved
    // into its window after it's made, which loses the field's focus...
    readonly property bool windowActive: Window.active
    // Where the pointer was last seen (global px), or null. Hover selects
    // only once it really moves: Qt also reports a still pointer when rows
    // appear under it, which would steal the selection from the keyboard...
    property var lastPointer: null
    // What the card says when there's no list...
    readonly property string emptyText: !loaded ? ""
        : history.missing ? "cliphist not found"
        : history.entries.length === 0 ? "no history"
        : shown.length === 0 ? "no match" : ""

    // Row glyph per kind, Nerd Font (cards aren't handed options)...
    readonly property var kindGlyphs: ({ text: "󰦨", file: "󰈤", folder: "󰉖", files: "󱀲", folders: "󰉕", image: "󰥶" })

    // Ask Nino to close the card...
    signal done()

    // A new filter starts at the newest match...
    onShownChanged: selected = shown.length > 0 ? 0 : -1
    // ...so the field takes the keys again once the window has them...
    onWindowActiveChanged: if (windowActive) input.forceActiveFocus()

    // The list, keeping the selection in view...
    ListView {
        id: list
        width: parent.width
        height: field.y - root.gap
        clip: true
        model: root.shown
        currentIndex: root.selected
        // Scroll to the selection without animating...
        highlightMoveDuration: 0
        boundsBehavior: Flickable.StopAtBounds
        // No flicking by mouse (the wheel and keys still scroll): a drag
        // here moves the card instead...
        acceptedButtons: Qt.NoButton
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool isSelected: index === root.selected
            width: list.width
            height: root.rowHeight
            Text {
                x: root.gap
                width: row.height
                height: row.height
                text: root.kindGlyphs[Clipboard.glyphKey(row.modelData, root.history.folders)]
                color: row.isSelected ? root.theme.accent : root.theme.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: row.height * 0.7
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            // Too long: "…", scrolls while selected...
            ScrollingText {
                x: row.height + root.gap * 2
                width: row.width - x - root.gap
                height: row.height
                text: Clipboard.rowText(row.modelData, root.history.folders)
                active: row.isSelected
                settings: root.theme.textScroll
                color: row.isSelected ? root.theme.accent : root.theme.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: row.height * 0.6
                verticalAlignment: Text.AlignVCenter
            }
            // Hover selects (a click comes in through tap()). No MouseArea
            // or TapHandler: either keeps the press, and the card couldn't
            // be dragged from here (lore.md L92)...
            HoverHandler {
                onPointChanged: root.hover(row.index, row, point.position)
            }
        }
    }

    // No list: why, centred and faint...
    Text {
        anchors.fill: list
        visible: root.emptyText !== ""
        text: root.emptyText
        color: root.theme.foreground
        opacity: 0.5
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        font.pixelSize: root.rowHeight * 0.6
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    // Bottom: the filter field, with the keyboard from the start...
    Item {
        id: field
        y: parent.height - height
        width: parent.width
        height: root.rowHeight
        Text {
            id: prompt
            x: root.gap
            width: parent.height
            height: parent.height
            text: "󰈲"
            color: root.theme.foreground
            opacity: 0.5
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: parent.height * 0.6
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        TextInput {
            id: input
            x: prompt.x + prompt.width + root.gap
            width: parent.width - x
            height: parent.height
            focus: true
            color: root.theme.foreground
            selectionColor: root.theme.accent
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: parent.height * 0.7
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            // ↑ ↓ move the selection, Enter copies it (Esc goes on up to Nino)...
            Keys.onUpPressed: root.step(-1)
            Keys.onDownPressed: root.step(1)
            Keys.onReturnPressed: root.copySelected()
            Keys.onEnterPressed: root.copySelected()
        }
    }

    // Nino hands over a click on the card (view coordinates): a left click
    // on a row copies it...
    function tap(gesture, x, y) {
        if (gesture !== "left") return;
        const p = list.mapFromItem(root, x, y);
        const i = list.indexAt(p.x + list.contentX, p.y + list.contentY);
        if (i >= 0) copy(shown[i]);
    }

    // Enter: copy the selected entry, if there is one...
    function copySelected() {
        if (selected >= 0) copy(shown[selected]);
    }

    // Put the entry back on the clipboard and close...
    function copy(entry) {
        history.copy(entry);
        done();
    }

    // The pointer at `pos` over row `index` (the row item): select it, if
    // the pointer has moved since it was last seen...
    function hover(index, rowItem, pos) {
        const p = rowItem.mapToGlobal(pos.x, pos.y);
        const moved = lastPointer !== null && (p.x !== lastPointer.x || p.y !== lastPointer.y);
        lastPointer = { x: p.x, y: p.y };
        if (moved) selected = index;
    }

    // Move the selection up or down, staying on the list...
    function step(by) {
        if (shown.length === 0) return;
        selected = Math.max(0, Math.min(shown.length - 1, selected + by));
    }
}
