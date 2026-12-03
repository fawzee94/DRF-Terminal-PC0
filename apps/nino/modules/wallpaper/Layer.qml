import QtQuick

// One wallpaper filling its screen: a still image. Says `ready` once it
// has something to show — or once it has failed (it stays black), so a
// crossfade never waits forever.
Item {
    id: root

    required property string file
    // "crop", "fit" or "stretch"...
    property string fit: "crop"

    signal ready()

    // True once loaded or failed — Backdrop checks it for a layer ready
    // before it was hooked up...
    property bool told: false

    Image {
        anchors.fill: parent
        source: "file://" + root.file
        asynchronous: true
        cache: false
        fillMode: root.fit === "fit" ? Image.PreserveAspectFit
            : root.fit === "stretch" ? Image.Stretch : Image.PreserveAspectCrop
        // Decoded at screen size, not the file's (memory)...
        sourceSize: Qt.size(root.width, root.height)
        onStatusChanged: if (status === Image.Ready || status === Image.Error) root.tell(status === Image.Error)
    }

    // Tell once, whatever happens first...
    function tell(failed) {
        if (told) return;
        told = true;
        if (failed) console.warn(`[wallpaper] can't show ${file}`);
        ready();
    }
}
