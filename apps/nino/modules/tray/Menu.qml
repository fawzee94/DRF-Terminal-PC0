import QtQuick
import Quickshell
import "../../lib"

// A tray app's menu in Nino's look: one row per entry — icon, text,
// check / radio mark, ▸ for a submenu; separators as lines; disabled
// entries faded. Hover or ↑ ↓ select; a click, Enter or → on a ▸ entry
// shows its submenu in place, under a "◂ name" row; a click on that row,
// ← or Esc goes back up (at the top: closes). A click or Enter on any
// other entry runs it and closes the menu. Closes when the app quits.
Item {
    id: root

    // Handed in by Nino (the card contract)...
    required property var theme
    required property var services
    // ...and what the service opened it with: { itemId }...
    required property var args

    // Ask Nino to close this menu...
    signal done()

    readonly property var tray: services.tray || null
    // The app, null once it has quit...
    readonly property var app: tray ? tray.itemById(args.itemId) : null
    // The submenus walked into, top level first: [{ entry, text }]...
    property var trail: []
    // The level shown: the newest submenu's opener, else the top one.
    // (levels.count: re-read once an opener is made)...
    readonly property var shownOpener: trail.length > 0 && levels.count === trail.length ? levels.objectAt(trail.length - 1) : opener
    readonly property var entries: shownOpener && shownOpener.children ? shownOpener.children.values : []
    // The selected row (−1: none)...
    property int selected: -1
    // Rows are fixed px: a fit-height card is sized from them...
    readonly property real rowHeight: 24
    readonly property real separatorHeight: 9
    readonly property real gap: 6

    // As tall as its rows: Nino sizes the card from this, up to its cap...
    implicitHeight: rows.height

    // The app quit: close (a submenu's parent closes too, on its own)...
    onAppChanged: if (app === null) done()

    // Lists the menu's entries (Quickshell fetches them from the app)...
    QsMenuOpener {
        id: opener
        menu: root.app === null ? null : root.app.menu
    }
    // One opener per submenu walked into — each level's stays open, so
    // the entries the trail holds stay alive (lore.md L58)...
    Instantiator {
        id: levels
        model: root.trail
        delegate: QsMenuOpener {
            required property var modelData
            menu: modelData.entry
        }
    }

    // Past the cap, the rows scroll (wheel, or keys keeping the selection
    // in view)...
    Flickable {
        id: scroller
        anchors.fill: parent
        contentHeight: rows.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // No mouse flicking: a drag moves the card...
        acceptedButtons: Qt.NoButton

        Column {
            id: rows
            width: scroller.width
            // In a submenu: "◂ name" on top, a click goes back up...
            Item {
                id: header
                readonly property bool isHeader: true
                readonly property bool isSelected: root.selected === -2
                visible: root.trail.length > 0
                width: rows.width
                height: visible ? root.rowHeight : 0
                Text {
                    x: root.gap
                    width: parent.width - 2 * root.gap
                    height: parent.height
                    text: root.trail.length > 0 ? "◂ " + root.trail[root.trail.length - 1].text : ""
                    color: header.isSelected ? root.theme.accent : root.theme.foreground
                    opacity: header.isSelected ? 1 : 0.6
                    elide: Text.ElideRight
                    font.family: root.theme.font.family
                    font.styleName: root.theme.font.styleName
                    font.pixelSize: root.rowHeight * 0.6
                    verticalAlignment: Text.AlignVCenter
                }
                HoverHandler {
                    onHoveredChanged: if (hovered && header.visible) root.selected = -2
                }
            }
            Repeater {
                id: repeater
                model: root.entries
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: index === root.selected
                    readonly property color ink: isSelected ? root.theme.accent : root.theme.foreground
                    width: rows.width
                    height: modelData.isSeparator ? root.separatorHeight : root.rowHeight
                    opacity: modelData.enabled || modelData.isSeparator ? 1 : 0.4

                    // A separator: a faint line across...
                    Rectangle {
                        visible: row.modelData.isSeparator
                        anchors.verticalCenter: parent.verticalCenter
                        x: root.gap
                        width: parent.width - 2 * root.gap
                        height: 1
                        color: root.theme.foreground
                        opacity: 0.3
                    }
                    // Check box / radio mark, else the entry's icon...
                    Text {
                        id: mark
                        visible: !row.modelData.isSeparator && root.markOf(row.modelData) !== ""
                        x: root.gap
                        width: row.height
                        height: row.height
                        text: root.markOf(row.modelData)
                        color: row.ink
                        font.family: root.theme.font.family
                        font.styleName: root.theme.font.styleName
                        font.pixelSize: row.height * 0.6
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    Image {
                        visible: !row.modelData.isSeparator && !mark.visible && row.modelData.icon !== ""
                        x: root.gap + row.height * 0.15
                        y: row.height * 0.15
                        width: row.height * 0.7
                        height: width
                        source: row.modelData.icon
                        sourceSize.width: width * 2
                        sourceSize.height: height * 2
                        fillMode: Image.PreserveAspectFit
                    }
                    // Too long: "…", scrolls while selected...
                    ScrollingText {
                        visible: !row.modelData.isSeparator
                        x: root.gap * 2 + row.height
                        width: arrow.x - x - root.gap
                        height: row.height
                        text: root.cleanText(row.modelData.text)
                        active: row.isSelected
                        settings: root.theme.textScroll
                        color: row.ink
                        font.family: root.theme.font.family
                        font.styleName: root.theme.font.styleName
                        font.pixelSize: row.height * 0.6
                        verticalAlignment: Text.AlignVCenter
                    }
                    Text {
                        id: arrow
                        visible: row.modelData.hasChildren
                        x: row.width - width - root.gap
                        width: row.height * 0.6
                        height: row.height
                        text: "▸"
                        color: row.ink
                        font.family: root.theme.font.family
                        font.pixelSize: row.height * 0.6
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    // Hover selects (a click comes in through tap()). No
                    // MouseArea or TapHandler: the card must still drag
                    // and get the press (lore.md L92)...
                    HoverHandler {
                        onHoveredChanged: if (hovered && root.selectable(row.modelData)) root.selected = row.index
                    }
                }
            }
        }
    }

    // A key from Nino (popups get keys this way): true when taken...
    function key(event) {
        if (event.key === Qt.Key_Up) step(-1);
        else if (event.key === Qt.Key_Down) step(1);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) choose(selected);
        else if (event.key === Qt.Key_Right) openSubmenu(selected);
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Escape) back();
        else return false;
        return true;
    }

    // Nino hands over a click on the card (view coordinates)...
    function tap(gesture, x, y) {
        if (gesture !== "left") return;
        const p = rows.mapFromItem(root, x, y);
        const hit = rows.childAt(p.x, p.y);
        if (hit === header) back();
        else if (hit !== null && hit.index !== undefined) choose(hit.index);
    }

    // Up one level; at the top, close...
    function back() {
        if (trail.length === 0) {
            done();
            return;
        }
        trail = trail.slice(0, -1);
        selected = -1;
        scroller.contentY = 0;
    }

    // Run entry `i` and close the menu, or open its submenu...
    function choose(i) {
        // -2: the "◂ name" row (hovered)...
        if (i === -2) {
            back();
            return;
        }
        const entry = entries[i];
        if (!entry || !selectable(entry)) return;
        if (entry.hasChildren) {
            openSubmenu(i);
            return;
        }
        entry.triggered();
        done();
    }

    // Show entry `i`'s submenu in place (not a submenu: nothing)...
    function openSubmenu(i) {
        const entry = entries[i];
        if (!entry || !selectable(entry) || !entry.hasChildren) return;
        trail = trail.concat([{ entry: entry, text: cleanText(entry.text) }]);
        selected = -1;
        scroller.contentY = 0;
    }

    // Move the selection by one, skipping separators and disabled entries,
    // and scroll it into view...
    function step(by) {
        // From nothing (or the "◂" row) ↓ starts at the top, ↑ at the bottom...
        let i = selected < 0 ? (by > 0 ? -1 : entries.length) : selected;
        for (let tries = 0; tries < entries.length; tries++) {
            i = (i + by + entries.length) % entries.length;
            if (selectable(entries[i])) {
                selected = i;
                showRow(i);
                return;
            }
        }
    }

    // Scroll so row `i` is in view...
    function showRow(i) {
        const row = repeater.itemAt(i);
        if (!row) return;
        if (row.y < scroller.contentY) scroller.contentY = row.y;
        else if (row.y + row.height > scroller.contentY + scroller.height) scroller.contentY = row.y + row.height - scroller.height;
    }

    // Can this entry be selected?
    function selectable(entry) {
        return entry && !entry.isSeparator && entry.enabled;
    }

    // A check box or radio mark (Nerd Font), "" for a plain entry...
    function markOf(entry) {
        const on = entry.checkState === Qt.Checked;
        if (entry.buttonType === QsMenuButtonType.CheckBox) return on ? "󰄲" : "󰄱";
        if (entry.buttonType === QsMenuButtonType.RadioButton) return on ? "󰄯" : "󰄰";
        return "";
    }

    // Menu text marks its shortcut letter with "_" (GTK): drop it ("__" is a
    // real underscore)...
    function cleanText(text) {
        return text.replace(/__/g, "\u0000").replace(/_/g, "").replace(/\u0000/g, "_");
    }
}
