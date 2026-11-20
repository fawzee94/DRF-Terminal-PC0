import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Wayland

// Video wallpaper: one window per screen, each playing the same file looped,
// muted and cropped to fill. Handed its path and layer by shell.qml rather
// than reading Config itself, so it could be lifted into another shell whole.
Scope {
    id: root

    // Absolute path to the video. Empty means no wallpaper windows at all.
    property string path: ""
    // "background" or "bottom": both stay under every window. Measured
    // separately because mango may redraw them differently.
    property string layer: "background"

    Variants {
        // No path, no screens to fill: Variants then makes no windows.
        model: root.path !== "" ? Quickshell.screens : []

        PanelWindow {
            required property var modelData
            screen: modelData

            WlrLayershell.layer: root.layer === "bottom" ? WlrLayer.Bottom : WlrLayer.Background
            WlrLayershell.namespace: "nino-wallpaper"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "black"

            // One player per screen: Qt's Video item cannot feed several
            // screens from one decoder. Crop keeps the 16:9 video undistorted
            // on the 16:10 monitor.
            Video {
                anchors.fill: parent
                source: "file://" + root.path
                muted: true
                autoPlay: true
                loops: MediaPlayer.Infinite
                fillMode: VideoOutput.PreserveAspectCrop
            }
        }
    }
}
