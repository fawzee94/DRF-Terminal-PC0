import QtQuick
import "Notes.js" as Notes
import "../../lib"

// The notes list card: every note, last edited first, a filter field at
// the bottom. ↑ ↓ or hover select; a left click or Enter opens the note
// in its own card, a right click copies its text; + (the card's button)
// makes a new note. Esc or ▼ closes; open notes stay.
Item {
    id: root

    // Handed in by Nino (the card contract)...
    required property var theme
    required property var services
    // The notes service; null until Nino has made it...
    readonly property var notes: services.notes
    readonly property bool loaded: notes !== null && notes.loaded
    // The notes matching what's typed...
    readonly property var shown: loaded ? notes.notes.filter(n => Notes.matches(n, input.text)) : []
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
        : notes.notes.length === 0 ? "no notes — + makes one"
        : shown.length === 0 ? "no match" : ""

    // Ask Nino to open a note in its own card (kind "note", keyed by its
    // file, so one note is never open twice)...
    signal openCard(string kind, string id, var args)

    // A new filter starts at the newest match...
    onShownChanged: selected = shown.length > 0 ? 0 : -1
    // ...so the field takes the keys again once the window has them...
    onWindowActiveChanged: if (windowActive) input.forceActiveFocus()
    // Read the folder afresh on every open, for files changed elsewhere
    // (the service may outlive a closed list while notes are open)...
    onNotesChanged: if (notes !== null) notes.reload()
    Component.onCompleted: if (notes !== null) notes.reload()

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
            // The title: too long, "…", scrolls while selected...
            ScrollingText {
                x: root.gap
                width: row.width - x * 2
                height: row.height
                text: Notes.titleOf(row.modelData)
                active: row.isSelected
                settings: root.theme.textScroll
                color: row.isSelected ? root.theme.accent : root.theme.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: row.height * 0.6
                verticalAlignment: Text.AlignVCenter
            }
            // Hover selects (clicks come in through tap()). No MouseArea:
            // it would keep the press, and the card couldn't be dragged
            // from here (lore.md L92)...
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
        wrapMode: Text.Wrap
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
            // ↑ ↓ move the selection, Enter opens it (Esc goes on up to Nino)...
            Keys.onUpPressed: root.step(-1)
            Keys.onDownPressed: root.step(1)
            Keys.onReturnPressed: root.openSelected()
            Keys.onEnterPressed: root.openSelected()
        }
    }

    // The card's own buttons (module.json): + makes a new note...
    function button(name) {
        if (name !== "add" || notes === null) return;
        const path = notes.newPath();
        openCard("note", path, { path: path });
    }

    // Enter: open the selected note, if there is one...
    function openSelected() {
        if (selected >= 0) open(shown[selected].path);
    }

    // Open a note in its own card beside this one...
    function open(path) {
        openCard("note", path, { path: path });
    }

    // Nino hands over a click on the card (view coordinates): on a row,
    // left opens the note, right copies its text...
    function tap(gesture, x, y) {
        const p = list.mapFromItem(root, x, y);
        const i = list.indexAt(p.x + list.contentX, p.y + list.contentY);
        if (i < 0) return;
        if (gesture === "left") open(shown[i].path);
        else if (gesture === "right") notes.copy(shown[i].path);
    }

    // The pointer at `pos` over row `index` (on `item`): select it, if the
    // pointer has moved since it was last seen...
    function hover(index, item, pos) {
        const p = item.mapToGlobal(pos.x, pos.y);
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
