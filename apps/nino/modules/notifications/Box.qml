import QtQuick
import Quickshell

// How one notification looks — shared by the popup and the history so
// they can't drift apart: the image (else the app's icon) on the left,
// the summary, a few lines of body, and the app's action buttons —
// outlined, centred along the bottom, in accent while the choice waits;
// once one was chosen, only that one, in foreground, no longer a button. Sizes itself from its own box. No clicks of its own: the
// card hands them in, and actionAt() says which button is where.
Item {
    id: root

    // The notification's record (Notifications.js), and the theme...
    required property var record
    required property var theme

    // The picture: the notification's image, else its app's icon ("" = none).
    // (Desktop entries load a moment after start: reading the list re-runs this then.)
    readonly property string picture: record && DesktopEntries.applications.values.length >= 0 ? pictureOf(record) : ""
    // The app's buttons; "default" is the click on the box itself. Chosen:
    // just the choice (identifier "" — not clickable)...
    readonly property var buttons: !record ? []
        : record.chosen !== undefined ? [{ identifier: "", text: record.chosen }]
        : record.actions.filter(a => a.identifier !== "default")
    // Room for text: a line height that fits title + 3 lines (+ buttons)...
    readonly property real lineHeight: height / (buttons.length > 0 ? 5.5 : 4.5)

    // The picture, a square as high as the box...
    Image {
        id: picture
        visible: root.picture !== ""
        width: visible ? root.height : 0
        height: root.height
        source: root.picture
        sourceSize.width: width
        sourceSize.height: height
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }

    // The text beside the picture...
    Column {
        x: picture.width + (picture.visible ? root.lineHeight / 2 : 0)
        width: root.width - x
        height: root.height
        Text {
            width: parent.width
            text: root.record ? root.record.summary : ""
            color: root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.bold: true
            font.pixelSize: root.lineHeight * 0.85
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.record ? root.record.body : ""
            // The app's light markup (<b>, <i>, links)...
            textFormat: Text.StyledText
            color: root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.lineHeight * 0.75
            wrapMode: Text.Wrap
            // At most 3 lines, the last cut with "…"...
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }

    // The app's buttons, outlined so they read as a choice, centred
    // under the text...
    Row {
        readonly property real textLeft: picture.width + (picture.visible ? root.lineHeight / 2 : 0)
        x: textLeft + (root.width - textLeft - width) / 2
        anchors.bottom: parent.bottom
        spacing: root.lineHeight / 2
        Repeater {
            id: actionButtons
            model: root.buttons
            Rectangle {
                required property var modelData
                width: label.implicitWidth + root.lineHeight
                height: root.lineHeight * 1.1
                radius: height / 4
                color: "transparent"
                // A choice waiting: accent (state info); the choice made: foreground...
                border.color: modelData.identifier === "" ? root.theme.foreground : root.theme.accent
                // Thicker while hovered (the card owns the clicks)...
                border.width: Math.max(1, root.lineHeight / 14) * (hover.hovered ? 2 : 1)
                HoverHandler { id: hover }
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: parent.modelData.text
                    color: parent.border.color
                    font.family: root.theme.font.family
                    font.styleName: root.theme.font.styleName
                    font.pixelSize: root.lineHeight * 0.75
                }
            }
        }
    }

    // The action button at (x, y) in this box, or ""...
    function actionAt(x, y) {
        for (let i = 0; i < actionButtons.count; i++) {
            const button = actionButtons.itemAt(i);
            const p = button.mapFromItem(root, x, y);
            if (p.x >= 0 && p.y >= 0 && p.x < button.width && p.y < button.height) return buttons[i].identifier;
        }
        return "";
    }

    // The image (a path gets "file://"), else the app's icon — a path, or
    // a name looked up in the icon theme — else its desktop entry's (by
    // the app's desktop-entry hint, else its name); "" if none found...
    function pictureOf(r) {
        if (r.image !== "") return r.image.startsWith("/") ? "file://" + r.image : r.image;
        if (r.appIcon.startsWith("/")) return "file://" + r.appIcon;
        if (r.appIcon.startsWith("file://")) return r.appIcon;
        const named = r.appIcon === "" ? "" : Quickshell.iconPath(r.appIcon, true);
        if (named !== "") return named;
        const entry = DesktopEntries.heuristicLookup(r.desktopEntry !== "" ? r.desktopEntry : r.appName);
        return entry && entry.icon !== "" ? Quickshell.iconPath(entry.icon, true) : "";
    }
}
