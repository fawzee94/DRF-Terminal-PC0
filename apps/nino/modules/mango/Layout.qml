import QtQuick
import "Mango.js" as Mango

// The layout of the shown monitor's active tag: mango's symbol ("DW"), or
// the author's glyph for it. Left click steps to the next one in `cycle`.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    // ...plus its "uses": { mango, screen } (a service may be null)...
    required property var services

    readonly property var mango: services.mango
    readonly property string ninoScreen: services.screen ? services.screen.name : ""
    // One monitor only ("all" falls back to Nino's screen, warned below)...
    readonly property var monitor: Mango.monitorsFor(mango ? mango.state : null, options.monitor, ninoScreen, false)[0] || null
    readonly property var layouts: mango ? mango.layouts : []
    // Names in `cycle` mango doesn't know, warned once each time they change...
    readonly property var unknown: Mango.unknownLayouts(options.cycle, layouts)
    onUnknownChanged: if (unknown.length > 0) console.warn(`[mango] layout cycle: unknown ${unknown.join(", ")} skipped`)

    Component.onCompleted: if (options.monitor === "all") console.warn('[mango] layout view: monitor "all" shows one layout only — using Nino\'s screen')

    Text {
        anchors.fill: parent
        text: root.monitor ? Mango.glyphFor(root.monitor.layout, root.layouts, root.options.glyphs) : ""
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
        if (gesture !== "left" || !mango || !monitor) return;
        const next = Mango.nextLayout(monitor.layout, options.cycle, layouts);
        if (next !== "") mango.setLayout(monitor.name, next);
    }
}
