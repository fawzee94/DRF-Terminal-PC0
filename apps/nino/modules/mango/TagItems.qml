import QtQuick
import "Mango.js" as Mango

// The tags item source: one item per tag of the chosen monitor(s), tag 0
// last on each (while the windows service runs), and the user's
// `groupSeparator` between monitors. Nino turns each into one grid entry
// (item modules).
Item {
    // Handed in by Nino: the entry's options and its "uses" services...
    required property var options
    required property var services

    readonly property var mango: services.mango || null
    readonly property string ninoScreen: services.screen ? services.screen.name : ""
    // The monitors shown, with tag 0 from the windows (none without them)...
    readonly property var shown: Mango.withTagZero(Mango.monitorsFor(mango ? mango.state : null, options.monitor, ninoScreen, true),
        services.windows ? services.windows.windows : null)
    // [{ key, data }] plus separators (Mango.js)...
    readonly property var items: Mango.tagItems(shown, options.groupSeparator)
}
