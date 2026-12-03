import QtQuick
import "Mango.js" as Mango

// The windows item source: which windows a windowIcon / windowRow entry
// shows, in order — one item per window, keyed by its id. Nino turns each
// into one grid entry (item modules).
Item {
    // Handed in by Nino: the entry's options and its "uses" services...
    required property var options
    required property var services

    readonly property var windowsService: services.windows || null
    readonly property var mango: services.mango || null
    readonly property string ninoScreen: services.screen ? services.screen.name : ""
    // [{ key, data }]: the windows the options pick (Mango.js)...
    readonly property var items: Mango.windowsFor(windowsService ? windowsService.windows : null, mango ? mango.state : null,
        options.monitor, ninoScreen, options.scope).map(w => ({ key: w.id, data: w }))
}
