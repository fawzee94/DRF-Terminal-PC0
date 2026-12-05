import QtQuick
import Quickshell
import Quickshell.Io
import "Launcher.js" as Launcher
import "Maths.js" as Maths
import "../../lib"

// The launcher card: the best item big at the top, the rest listed under
// it, the search field at the bottom. Empty field: the last launched items.
// Typing: apps, folders and files — up to 3 of each under a label, then the
// rest. Enter or a click launches and closes; Esc (Nino's card) closes.
Item {
    id: root

    // Handed in by Nino (the card contract)...
    required property var theme
    // Desktop entries as plain objects — a binding: the list fills in
    // after the first read (lore.md L53, L76)...
    readonly property var apps: DesktopEntries.applications.values.map(plainApp)
    readonly property var rows: Launcher.rowsFrom(apps)
    // The recents, newest first, from the state file...
    property var recents: Launcher.parseRecents(recentsFile.text())
    // What the list shows right now...
    // A sum's result (null if what's typed isn't one), always shown first...
    // A command typed after ">" ({ command, private }), else null...
    readonly property var cmd: Launcher.commandOf(input.text)
    // The past commands, newest first, from their own state file...
    property var history: Launcher.parseHistory(historyFile.text())
    readonly property var maths: input.text === "" || cmd !== null ? null : Launcher.mathsItem(input.text, Maths)
    // Apps matching what's typed: fzf's order once it answers, else ours...
    readonly property var appMatches: search.appOrder !== null
        ? search.appOrder.map(i => rows[i]).filter(r => r !== undefined)
        : Launcher.search(rows, input.text)
    // What the list would show now: recents, a sum and its apps, or the
    // header, groups and rest (labels are entries too)...
    readonly property var live: input.text === "" ? Launcher.recentItems(recents, rows, Maths, search.existing)
        : cmd ? Launcher.commandLayout(cmd.command, history)
        : maths ? [maths].concat(Launcher.search(rows, input.text))
        : Launcher.layout({ app: appMatches, folder: search.items.filter(i => i.kind === "folder"),
            file: search.items.filter(i => i.kind === "file") }, input.text, maxShown, search.useFzf)
    // Once an arrow is pressed the list is held as it was (null: live)...
    property var frozen: null
    readonly property var shown: frozen !== null ? frozen : live
    // The selected entry, 0 = the top one (−1: none, when nothing's shown)...
    property int selected: shown.length > 0 ? 0 : -1
    readonly property var current: selected >= 0 && selected < shown.length ? shown[selected] : null
    // The top item (shown big), and the rest (the list)...
    readonly property var first: shown.length > 0 ? shown[0] : null
    readonly property var rest: shown.slice(1)
    // What an empty list says ("" while anything's shown)...
    readonly property string emptyText: Launcher.placeholder(shown.length, input.text, search.busy)
    // The top item is a sum: "=" on top, the result very big under it,
    // then the expression...
    // Only while typing: a remembered sum gets a plain header...
    readonly property bool firstIsMaths: first !== null && first.kind === "maths" && input.text !== ""
    // Sizes from the card's own box...
    readonly property real rowHeight: Math.round(height / 15)
    readonly property real iconSize: rowHeight * 4
    // A sum's header: "=" as big as an app icon, a result 6 rows tall,
    // the expression...
    readonly property real resultHeight: rowHeight * 6
    readonly property real expressionHeight: rowHeight * 1.3
    readonly property real headerHeight: firstIsMaths
        ? iconSize + resultHeight + expressionHeight + gap * 2
        : iconSize + gap + rowHeight
    readonly property real gap: Math.round(rowHeight / 4)
    readonly property real labelHeight: Math.round(rowHeight * 0.7)

    // How many recents are kept...
    readonly property int recentsMax: 20
    // How many past commands are kept...
    readonly property int historyMax: 100
    // How many items the list shows at most while typing...
    readonly property int maxShown: 50
    // Magnifier (nothing selected) and app (no icon found) glyphs, Nerd Font...
    readonly property string searchGlyph: ""
    readonly property string appGlyph: ""
    readonly property string mathsGlyph: "="
    readonly property string commandGlyph: ">"
    readonly property string folderGlyph: "\uf07b"
    readonly property string fileGlyph: "\uf15b"

    // Ask Nino to close the card...
    signal done()

    // Is this card's window the one with the keyboard? The card is moved
    // into its window after it's made, which loses the field's focus...
    readonly property bool windowActive: Window.active
    // Where the pointer was last seen (global px), or null. Hover selects
    // only once it really moves: Qt also reports a still pointer when rows
    // appear under it, which would steal the selection from the keyboard...
    property var lastPointer: null

    // A new list starts at its first row (a held list re-read as the same
    // one keeps the selection)...
    property var lastShown: null
    onShownChanged: {
        if (shown === lastShown) return;
        lastShown = shown;
        selected = Launcher.startSelection(shown, cmd);
    }
    // Are the folders and files of the recents still there?
    Component.onCompleted: search.checkExisting(recents.filter(r => r.kind === "folder" || r.kind === "file").map(r => r.id))

    // Finds folders and files (not while it's a sum), ranks apps with fzf...
    FileSearch {
        id: search
        home: Quickshell.env("HOME")
        tempDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
        query: root.maths || root.cmd ? "" : input.text
        // Each new query: apps ranked afresh...
        onQueryChanged: rankApps(root.rows.map(r => r.name))
    }
    // ...so the field takes the keys again once the window has them...
    onWindowActiveChanged: if (windowActive) input.forceActiveFocus()

    // The recents file, in Quickshell's state folder. Read at once (the
    // card is made fresh on every open); missing is fine (no recents)...
    FileView {
        id: recentsFile
        path: Quickshell.statePath("launcher.json")
        blockLoading: true
        printErrors: false
    }
    // The command history, read the same way...
    FileView {
        id: historyFile
        path: Quickshell.statePath("launcher-commands.json")
        blockLoading: true
        printErrors: false
    }

    // Top: the first item big, its name centred under it — or the
    // magnifier when nothing's shown. Selected, its name turns accent...
    Column {
        id: header
        width: parent.width
        height: root.headerHeight
        spacing: root.gap
        ItemIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            size: root.iconSize
            icon: root.first ? root.first.icon : ""
            glyph: root.first ? root.glyphFor(root.first) : root.searchGlyph
            // Nothing shown: the magnifier is dim, its text under it...
            opacity: root.first ? 1 : 0.4
        }
        // A sum's result, very big (long ones shrink to fit the width)...
        Text {
            visible: root.firstIsMaths
            width: header.width
            height: root.resultHeight
            text: root.firstIsMaths ? root.first.name : ""
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: root.selected === 0 ? root.theme.accent : root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.resultHeight
            fontSizeMode: Text.Fit
            minimumPixelSize: 4
        }
        // Too long: "…", scrolls while selected...
        ScrollingText {
            visible: !root.firstIsMaths
            width: header.width
            height: root.rowHeight
            // A remembered sum shows its expression and result...
            text: root.first ? (root.first.kind === "maths" ? root.first.id + " = " + root.first.name : root.first.name) : root.emptyText
            opacity: root.first ? 1 : 0.6
            active: root.first !== null && root.selected === 0
            settings: root.theme.textScroll
            horizontalAlignment: Text.AlignHCenter
            color: root.first !== null && root.selected === 0 ? root.theme.accent : root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.rowHeight * 0.7
            verticalAlignment: Text.AlignVCenter
        }
        // A sum's expression, faint, under its result (scrolls while selected)...
        ScrollingText {
            visible: root.firstIsMaths
            width: header.width
            height: root.expressionHeight
            text: root.firstIsMaths ? root.first.id : ""
            active: root.selected === 0
            settings: root.theme.textScroll
            horizontalAlignment: Text.AlignHCenter
            color: root.theme.foreground
            opacity: 0.6
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.expressionHeight * 0.8
            verticalAlignment: Text.AlignVCenter
        }
    }

    // Hover selects the top item (a click comes in through tap()). No
    // MouseArea: it would keep the press, and the card couldn't be
    // dragged from here (lore.md L92)...
    Item {
        id: headerArea
        width: parent.width
        height: root.headerHeight
        HoverHandler {
            enabled: root.first !== null
            onPointChanged: root.hover(0, headerArea, point.position)
        }
    }

    // The list: the items after the top one, keeping the selection in
    // view. Row i is item i + 1...
    ListView {
        id: list
        y: header.height + root.gap
        width: parent.width
        height: field.y - root.gap - y
        clip: true
        model: root.rest
        currentIndex: root.selected - 1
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
            // A group's label ("apps", "folders", "files"): small, faint, not
            // selectable...
            readonly property bool isLabel: modelData.kind === "label"
            width: list.width
            height: isLabel ? root.labelHeight : root.rowHeight
            Text {
                visible: row.isLabel
                x: root.gap
                width: row.width - x - root.gap
                height: row.height
                text: row.modelData.name
                color: root.theme.foreground
                opacity: 0.5
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: row.height * 0.75
                verticalAlignment: Text.AlignBottom
            }
            ItemIcon {
                visible: !row.isLabel
                x: root.gap
                size: row.height
                icon: row.modelData.icon
                glyph: root.glyphFor(row.modelData)
            }
            // Too long: "…", scrolls while selected...
            ScrollingText {
                visible: !row.isLabel
                x: row.height + root.gap * 2
                width: row.width - x - root.gap
                height: row.height
                // A remembered sum shows its expression and result...
                text: root.rowText(row.modelData)
                active: row.index + 1 === root.selected
                settings: root.theme.textScroll
                // The selected row's name is accent...
                color: row.index + 1 === root.selected ? root.theme.accent : root.theme.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: row.height * 0.6
                verticalAlignment: Text.AlignVCenter
            }
            // Hover selects (a click comes in through tap())...
            HoverHandler {
                enabled: !row.isLabel
                onPointChanged: root.hover(row.index + 1, row, point.position)
            }
        }
    }

    // Bottom: the search field, with the keyboard from the start...
    Item {
        id: field
        y: parent.height - height
        width: parent.width
        height: root.rowHeight
        // Pulses while a search runs, still otherwise...
        Rectangle {
            id: busy
            x: root.gap / 2
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(parent.height / 4)
            height: width
            radius: width / 2
            color: root.theme.accent
            opacity: search.running ? 1 : 0.25
            SequentialAnimation on opacity {
                running: search.running
                loops: Animation.Infinite
                NumberAnimation { to: 0.2; duration: 400 }
                NumberAnimation { to: 1; duration: 400 }
            }
        }
        TextInput {
            id: input
            x: busy.x + busy.width + root.gap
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
            // ↑ ↓ move the selection, Enter launches it (Esc goes on up to Nino)...
            Keys.onUpPressed: root.choose(-1)
            Keys.onDownPressed: root.choose(1)
            Keys.onReturnPressed: if (root.current) root.launch(root.current)
            Keys.onEnterPressed: if (root.current) root.launch(root.current)
            // Tab puts the selected command into the field, to edit...
            Keys.onTabPressed: {
                if (!root.current || root.current.kind !== "command") return;
                text = Launcher.commandText(root.current.id, root.cmd !== null && root.cmd.private);
                cursorPosition = text.length;
            }
            // Anything typed: a live list again...
            onTextChanged: root.frozen = null
        }
    }

    // An icon from the theme, or a glyph when there's none...
    component ItemIcon: Item {
        id: box
        property real size
        property string icon
        property string glyph
        // "" when the theme has no such icon (check: true)...
        readonly property string path: box.icon === "" ? "" : Quickshell.iconPath(box.icon, true)
        width: size
        height: size
        Image {
            anchors.fill: parent
            anchors.margins: box.size * 0.1
            visible: box.path !== ""
            source: box.path
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        Text {
            anchors.fill: parent
            visible: box.path === ""
            text: box.glyph
            color: root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: box.size * 0.6
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    // Start the item (the app or its action), remember it, close. A sum's
    // result is copied instead, and not remembered...
    function launch(chosen) {
        if (chosen.kind === "maths") {
            Quickshell.clipboardText = chosen.name;
            remember(chosen);
            done();
            return;
        }
        // A command runs in an interactive bash (the author's aliases work),
        // detached, a notification if it fails; saved unless it was private...
        if (chosen.kind === "command") {
            Quickshell.execDetached(Launcher.watched(["bash", "-ic", chosen.id], "Command failed: " + chosen.id));
            if (!(cmd && cmd.private)) {
                history = Launcher.withCommand(history, chosen.id, historyMax);
                historyFile.setText(JSON.stringify(history));
                remember(chosen);
            }
            done();
            return;
        }
        // A folder opens in the file manager, a file in its own app (a
        // notification if nothing can open it)...
        if (chosen.kind === "folder" || chosen.kind === "file") {
            Quickshell.execDetached(Launcher.watched(["xdg-open", chosen.id],
                (chosen.kind === "folder" ? "Folder" : "File") + " launch failed: " + chosen.name));
            remember(chosen);
            done();
            return;
        }
        const entry = DesktopEntries.byId(chosen.id);
        if (entry === null) return;
        const action = chosen.action === "" ? null : entry.actions.find(a => a.id === chosen.action);
        if (action) action.execute();
        else entry.execute();
        remember(chosen);
        done();
    }

    // Put it first in the recents and save the file...
    function remember(chosen) {
        recents = Launcher.withRecent(recents, chosen, recentsMax);
        recentsFile.setText(JSON.stringify(recents));
    }

    // Nino hands over a click on the card (view coordinates): a left click
    // on the top item or a list row (not a label) launches it...
    function tap(gesture, x, y) {
        if (gesture !== "left") return;
        if (y < root.headerHeight) {
            if (first !== null) launch(first);
            return;
        }
        const p = list.mapFromItem(root, x, y);
        const i = list.indexAt(p.x + list.contentX, p.y + list.contentY);
        if (i >= 0 && rest[i].kind !== "label") launch(rest[i]);
    }

    // The pointer at `pos` over item `index` (on `item`): select it, if the
    // pointer has moved since it was last seen...
    function hover(index, item, pos) {
        const p = item.mapToGlobal(pos.x, pos.y);
        const moved = lastPointer !== null && (p.x !== lastPointer.x || p.y !== lastPointer.y);
        lastPointer = { x: p.x, y: p.y };
        if (moved) selected = index;
    }

    // An arrow: the search stops and the list holds still, then the
    // selection moves...
    function choose(by) {
        if (frozen === null) {
            frozen = shown;
            search.stop();
        }
        step(by);
    }

    // Move the selection up or down to the next item, skipping labels and
    // staying on the list...
    function step(by) {
        const at = Launcher.selectable(shown);
        if (at.length === 0) return;
        const here = at.indexOf(selected);
        selected = at[Math.max(0, Math.min(at.length - 1, here + by))];
    }

    // A list row's text: a sum with its result; a command in the recents
    // with its ">" (in command mode the ">" is already typed)...
    function rowText(i) {
        if (i.kind === "maths") return i.id + " = " + i.name;
        if (i.kind === "command" && cmd === null) return "> " + i.id;
        return i.name;
    }

    // The glyph shown when an item has no icon...
    function glyphFor(i) {
        if (i.kind === "maths") return mathsGlyph;
        if (i.kind === "command") return commandGlyph;
        if (i.kind === "folder") return folderGlyph;
        if (i.kind === "file") return fileGlyph;
        return appGlyph;
    }

    // A desktop entry → the plain object Launcher.js works with...
    function plainApp(entry) {
        return {
            id: entry.id, name: entry.name, icon: entry.icon, noDisplay: entry.noDisplay,
            actions: entry.actions.map(a => ({ id: a.id, name: a.name, icon: a.icon }))
        };
    }
}
