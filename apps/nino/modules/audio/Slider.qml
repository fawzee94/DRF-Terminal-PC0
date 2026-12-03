import QtQuick
import Quickshell.Services.Pipewire
import "Audio.js" as Audio

// The output volume as a thin horizontal bar: faint track, solid fill up
// to the level (at most 100 %). Press or drag on it to set 0–100 %.
Item {
    id: root

    // Handed in by Nino (the module contract) — every view declares all four...
    required property var cells
    required property var options
    required property var theme
    required property int index

    // The default output, tracked so PipeWire fills in its volume...
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : true

    // Sized from the box: a line a tenth of its height, kept clear of the
    // ends by a fifth of the height...
    readonly property real lineWidth: Math.max(1, height * 0.1)
    readonly property real margin: height * 0.2

    // Muted: still the level, but faint...
    opacity: muted ? 0.4 : 1

    // The track, the whole usable width...
    Rectangle {
        id: track
        x: root.margin
        width: root.width - 2 * root.margin
        height: root.lineWidth
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        color: root.theme.foreground
        opacity: 0.3
    }

    // The fill, from the left end up to the level...
    Rectangle {
        x: track.x
        width: track.width * Math.min(root.volume, 1)
        height: track.height
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        color: root.theme.foreground
    }

    // A press-owner: left presses here are the slider's (Nino can't be
    // dragged from it); the press point sets the level, and so does every
    // move while held...
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        onPressed: mouse => root.setLevel(mouse.x)
        onPositionChanged: mouse => root.setLevel(mouse.x)
    }

    // Set the volume a pointer at `x` (in this view) means...
    function setLevel(x) {
        if (sink && sink.audio) sink.audio.volume = Audio.levelAt(x - track.x, track.width);
    }
}
