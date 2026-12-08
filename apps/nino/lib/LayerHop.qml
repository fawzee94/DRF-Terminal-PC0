import QtQuick
import Quickshell.Wayland

// Brings a layer-shell window to the top of its layer. Layer-shell has no
// "raise", but a compositor that moves a surface to a new layer puts it on
// top there (Mango does): so the window hops to another layer for one
// frame, then back. A layer change only reaches the compositor with a
// drawn frame, so each step asks for one — two changes in the same frame
// cancel out. Reusable: bind the window's WlrLayershell.layer to `layer`
// and hand in `frames`.
QtObject {
    id: hop

    // The layer the window lives on...
    property int home: WlrLayer.Overlay
    // The QQuickWindow drawing it (an item's Window.window): its frames...
    property var frames: null
    // 0 resting; 1 on the other layer, waiting for that frame; 2 back
    // home, waiting for that frame...
    property int step: 0
    // The layer to show now — bind WlrLayershell.layer to this...
    readonly property int layer: step === 1 ? (home === WlrLayer.Overlay ? WlrLayer.Top : WlrLayer.Overlay) : home

    // Both frames are out: the window is on top...
    signal raised()

    function raise() {
        if (step !== 0) return;
        step = 1;
        redraw();
    }

    // Each frame out moves the hop on a step...
    property Connections watch: Connections {
        target: hop.step !== 0 ? hop.frames : null
        function onFrameSwapped() {
            if (hop.step === 1) {
                hop.step = 2;
                hop.redraw();
            } else {
                hop.step = 0;
                hop.raised();
            }
        }
    }

    // Ask for a new frame...
    function redraw() {
        if (frames) frames.update();
    }
}
