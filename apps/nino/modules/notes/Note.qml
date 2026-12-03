import QtQuick
import Quickshell.Io

// One note in its own card (a sticky note): the file's text, editable.
// Saved 1 s after typing stops and once more on close; a note closed
// empty is deleted. Esc or ▼ closes.
Item {
    id: root

    // Handed in by Nino (the card contract), and by the list: { path }...
    required property var theme
    required property var services
    required property var args
    // The notes service (for the list to follow saves); null until made...
    readonly property var notes: services.notes
    // The text as last written to the file (or read from it)...
    property string written: ""
    // Is this card's window the one with the keyboard? The card is moved
    // into its window after it's made, which loses the editor's focus...
    readonly property bool windowActive: Window.active

    // How long typing must pause before the note is saved...
    readonly property int saveDelayMs: 1000

    onWindowActiveChanged: if (windowActive) editor.forceActiveFocus()
    // The file's text when the card opens ("" for a new note)...
    Component.onCompleted: {
        written = file.text();
        editor.text = written;
    }
    // Closing: write what's left, or delete the note if it's empty...
    Component.onDestruction: finish()

    // The note's file. Blocking, so the last save on close is written
    // before the card is gone; a new note's missing file is no error...
    FileView {
        id: file
        path: root.args.path
        blockLoading: true
        blockWrites: true
        printErrors: false
    }

    // Typing restarts the wait; once it runs out, save...
    Timer {
        id: saveTimer
        interval: root.saveDelayMs
        onTriggered: root.save()
    }

    // The editor: the whole card, wrapped lines, scrolls when long...
    Flickable {
        id: scroller
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: editor.contentHeight
        boundsBehavior: Flickable.StopAtBounds
        // No flicking by mouse (the wheel still scrolls): a drag in the
        // text selects it; the card moves by its frame...
        acceptedButtons: Qt.NoButton
        TextEdit {
            id: editor
            width: scroller.width
            height: Math.max(scroller.height, contentHeight)
            focus: true
            wrapMode: TextEdit.Wrap
            color: root.theme.foreground
            selectionColor: root.theme.accent
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: Math.max(8, Math.round(scroller.height / 14))
            onTextChanged: if (text !== root.written) saveTimer.restart()
            // Keep the cursor in view while typing past the bottom...
            onCursorRectangleChanged: scroller.contentY = Math.max(0, Math.min(cursorRectangle.y,
                Math.max(scroller.contentY, cursorRectangle.y + cursorRectangle.height - scroller.height)))
        }
    }

    // Closing: an empty note is deleted, anything else saved...
    function finish() {
        saveTimer.stop();
        if (editor.text.trim() === "") {
            if (notes !== null) notes.remove(args.path);
            return;
        }
        save();
    }

    // Write the text if it changed, and tell the list. An empty note
    // isn't written while typing (it's deleted on close instead)...
    function save() {
        if (editor.text === written || editor.text.trim() === "") return;
        file.setText(editor.text);
        written = editor.text;
        if (notes !== null) notes.saved(args.path, written);
    }
}
