import QtQuick
import Quickshell
import "Calendar.js" as Calendar

// Timekeeping's context card: the time, the date, and this month's
// calendar with today in accent. Everything is sized from the box.
Item {
    id: root

    // Handed in by Nino (the card contract): colours and font...
    required property var theme
    // Today's month as cells (weeks from Monday), redone as the date changes...
    readonly property var cells: Calendar.monthCells(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
    // The calendar's rows: the weekday header, then 6 weeks at most...
    readonly property real rowHeight: height * 0.5 / 7
    readonly property real columnWidth: width / 7

    // The system clock, ticking each minute...
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors.fill: parent

        // The time, as big as its quarter of the card allows...
        Text {
            width: root.width
            height: root.height * 0.25
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: root.theme.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            // Start huge and let Qt shrink it to fit (an explicit box, lore.md L73)...
            font.pixelSize: 1000
            fontSizeMode: Text.Fit
            minimumPixelSize: 4
        }

        // The full date, then the month's name...
        Repeater {
            model: ["dddd d MMMM", "MMMM yyyy"]
            delegate: Text {
                required property string modelData
                width: root.width
                height: root.height * 0.125
                text: Qt.formatDateTime(clock.date, modelData)
                color: root.theme.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: 1000
                fontSizeMode: Text.Fit
                minimumPixelSize: 4
            }
        }

        // Weekday initials, Monday first, in the system's language...
        Row {
            Repeater {
                // Qt numbers days Sunday 0 … Saturday 6: Monday first...
                model: [1, 2, 3, 4, 5, 6, 0]
                delegate: Text {
                    required property int modelData
                    width: root.columnWidth
                    height: root.rowHeight
                    text: Qt.locale().dayName(modelData, Locale.ShortFormat).slice(0, 2)
                    color: root.theme.foreground
                    opacity: 0.6
                    font.family: root.theme.font.family
                    font.styleName: root.theme.font.styleName
                    font.pixelSize: root.rowHeight * 0.7
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // The days, seven to a row; blanks before the 1st...
        Grid {
            columns: 7
            Repeater {
                model: root.cells
                delegate: Text {
                    required property var modelData
                    width: root.columnWidth
                    height: root.rowHeight
                    text: modelData.day > 0 ? modelData.day : ""
                    // Today is the toggled-on thing: accent...
                    color: modelData.today ? root.theme.accent : root.theme.foreground
                    font.family: root.theme.font.family
                    font.styleName: root.theme.font.styleName
                    font.pixelSize: root.rowHeight * 0.7
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
