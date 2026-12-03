import QtQuick
import QtQuick.Shapes
import "../lib/FramePath.js" as FramePath

// The tarot frame line on a card: a rounded line inset from the card's
// edge, with a gap at the bottom centre (for a symbol or buttons). Fills
// its card; drawn from the card's live size, so it follows a morph.
Shape {
    id: root

    // The card's corner radius...
    property real radius: 0
    // How thick the line is, and its colour...
    property real lineWidth: 1
    property color color: "white"
    // From the card's edge to the line's outer edge: top/sides, and bottom...
    property real inset: 0
    property real bottomInset: 0
    // How wide the bottom gap is (0 = a closed frame)...
    property real gap: 0

    anchors.fill: parent
    // Smoothed edges: the default renderer only lights pixels whose centre
    // the line covers, so a thin line vanishes and flickers as Nino moves...
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: root.color
        strokeWidth: root.lineWidth
        fillColor: "transparent"
        PathSvg {
            // Insets reach the line's outer edge, not its middle: the path runs
            // half a line width further in, so the whole line stays inside the
            // card (centred on the edge, half was clipped and flickered)...
            path: FramePath.framePath(root.width, root.height, root.radius,
                root.inset + root.lineWidth / 2, root.bottomInset + root.lineWidth / 2, root.gap)
        }
    }
}
