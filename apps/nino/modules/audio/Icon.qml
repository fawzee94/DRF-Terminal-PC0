import QtQuick
import Quickshell.Services.Pipewire
import "Audio.js" as Audio

// A speaker glyph showing the output volume's level, or mute. Left click
// toggles mute.
Item {
    id: root

    // Handed in by Nino (the module contract) — every view declares all four...
    required property var cells
    required property var options
    required property var theme
    required property int index

    // The default output; PipeWire only fills in its volume while something
    // tracks it...
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }
    // No sink (yet): shown as muted and silent...
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : true

    Text {
        anchors.fill: parent
        text: Audio.glyphFor(root.volume, root.muted, root.options.glyphs)
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }

    // Nino hands over the left click listed in module.json's "taps"...
    function tap(gesture) {
        if (gesture === "left" && sink && sink.audio) sink.audio.muted = !sink.audio.muted;
    }
}
