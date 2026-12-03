import QtQuick
import QtQuick.Dialogs
import Quickshell
import "Wallpaper.js" as Wallpaper

// The wallpaper's card: screen tabs (hidden while synced), the current
// wallpaper (a small still), previous / next,
// then one row per setting — click a row to change it.
Item {
    id: root

    // Handed in by Nino (the card contract)...
    required property var theme
    // ...plus its "uses": { wallpaper, screen } (a service may be null)...
    required property var services

    readonly property var wallpaper: services.wallpaper
    readonly property var state: wallpaper ? wallpaper.state : null
    // The screen the card works on: Nino's at first, then the tab picked...
    property string tab: ""
    readonly property string screenName: tab !== "" ? tab : services.screen ? services.screen.name : ""
    readonly property var shown: state && screenName !== "" ? Wallpaper.shownFor(state, screenName) : null
    readonly property bool synced: state !== null && state.sync

    // Sizes: a 16:9 still the card's width, the rest shared by the tab
    // row (1), previous / next (1.5) and five settings (1.2 each)...
    readonly property real rowHeight: (height - width * 9 / 16) / 8.5
    readonly property real fontSize: rowHeight * 0.6

    Column {
        anchors.fill: parent

        // Screen tabs, the one shown in accent...
        Row {
            visible: !root.synced
            height: root.rowHeight
            Repeater {
                model: Quickshell.screens.map(s => s.name)
                delegate: Text {
                    required property string modelData
                    width: root.width / Quickshell.screens.length
                    height: root.rowHeight
                    text: modelData
                    color: modelData === root.screenName ? root.theme.accent : root.theme.foreground
                    opacity: modelData === root.screenName ? 1 : 0.6
                    font.family: root.theme.font.family
                    font.styleName: root.theme.font.styleName
                    font.pixelSize: root.fontSize * 0.85
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.tab = parent.modelData
                    }
                }
            }
        }
        // While synced: one line saying so, in the tabs' place...
        Text {
            visible: root.synced
            width: root.width
            height: root.rowHeight
            text: "all screens"
            color: root.theme.foreground
            opacity: 0.6
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.fontSize * 0.85
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        // The current wallpaper: a small still (decoded at card size)...
        Item {
            width: root.width
            height: root.width * 9 / 16
            readonly property string file: root.shown ? root.shown.file : ""
            Image {
                anchors.fill: parent
                visible: parent.file !== ""
                source: visible ? "file://" + parent.file : ""
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(width, height)
            }
            Text {
                anchors.fill: parent
                visible: parent.file === ""
                text: "nothing to show"
                color: root.theme.foreground
                opacity: 0.6
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: root.fontSize
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        // ◀ name ▶...
        Row {
            height: root.rowHeight * 1.5
            CardButton { width: root.rowHeight * 1.5; label: "◀"; onClicked: root.wallpaper.previous(root.screenName) }
            Text {
                width: root.width - root.rowHeight * 3
                height: parent.height
                text: root.shown ? Wallpaper.baseName(root.shown.file) : ""
                color: root.theme.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: root.fontSize
                elide: Text.ElideMiddle
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            CardButton { width: root.rowHeight * 1.5; label: "▶"; onClicked: root.wallpaper.next(root.screenName) }
        }

        SettingRow {
            label: "folder"
            value: root.shown ? Wallpaper.baseName(root.shown.folder) || "none" : ""
            onClicked: folderDialog.open()
        }
        SettingRow {
            label: "every"
            value: root.shown ? root.shown.every : ""
            onClicked: root.wallpaper.setEvery(root.screenName, Wallpaper.stepEvery(root.shown.every, 1))
            onWheeled: up => root.wallpaper.setEvery(root.screenName, Wallpaper.stepEvery(root.shown.every, up ? 1 : -1))
        }
        SettingRow {
            label: "order"
            value: root.shown ? root.shown.order : ""
            onClicked: root.wallpaper.setOrder(root.screenName, root.shown.order === "random" ? "ordered" : "random")
        }
        SettingRow {
            label: "fit"
            value: root.shown ? root.shown.fit : ""
            onClicked: root.wallpaper.setFit(root.screenName, Wallpaper.nextFit(root.shown.fit))
        }
        SettingRow {
            label: "sync"
            value: root.synced ? "● on" : "○ off"
            onClicked: root.wallpaper.setSync(!root.synced, root.screenName)
        }
    }

    // Qt's own folder picker (works from Quickshell, lore.md L86)...
    FolderDialog {
        id: folderDialog
        currentFolder: root.shown && root.shown.folder !== "" ? "file://" + root.shown.folder : ""
        onAccepted: root.wallpaper.setFolder(root.screenName, Wallpaper.pathOf(selectedFolder))
    }

    // One setting: its name dim on the left, its value on the right, the
    // value in accent under the pointer. Click (or wheel) to change...
    component SettingRow: Item {
        id: row
        property string label
        property string value
        signal clicked()
        signal wheeled(bool up)
        width: root.width
        height: root.rowHeight * 1.2
        visible: root.wallpaper !== null && root.shown !== null
        Text {
            anchors.left: parent.left
            anchors.leftMargin: root.rowHeight * 0.4
            height: parent.height
            text: row.label
            color: root.theme.foreground
            opacity: 0.6
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.fontSize
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: root.rowHeight * 0.4
            width: parent.width * 0.6
            height: parent.height
            text: row.value
            color: area.containsMouse ? root.theme.accent : root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.fontSize
            elide: Text.ElideLeft
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: row.clicked()
            onWheel: wheel => row.wheeled(wheel.angleDelta.y > 0)
        }
    }

    // A one-glyph button, accent under the pointer...
    component CardButton: Text {
        id: button
        property string label
        signal clicked()
        height: root.rowHeight * 1.5
        text: label
        color: buttonArea.containsMouse ? root.theme.accent : root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        font.pixelSize: root.fontSize
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        MouseArea {
            id: buttonArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.wallpaper !== null && root.shown !== null
            onClicked: button.clicked()
        }
    }
}
