import QtQuick

// The tray item source: one item per shown tray app, keyed by its id.
// Nino turns each into one grid entry (item modules).
Item {
    // Handed in by Nino: the entry's options and its "uses" services...
    required property var options
    required property var services

    readonly property var tray: services.tray || null
    // [{ key, data }]: data is the app's SystemTrayItem...
    readonly property var items: tray ? tray.items.map(app => ({ key: app.id, data: app })) : []
}
