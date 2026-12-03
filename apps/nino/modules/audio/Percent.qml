import QtQuick
import Quickshell.Services.Pipewire
import "Audio.js" as Audio

// The output volume as "42%", dimmed while muted.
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

    Text {
        anchors.fill: parent
        text: Audio.percentText(root.volume)
        color: root.theme.foreground
        // Muted: still the level, but faint...
        opacity: root.muted ? 0.4 : 1
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }
}
