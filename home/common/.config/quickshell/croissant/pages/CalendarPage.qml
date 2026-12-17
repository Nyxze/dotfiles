import ".."
import "../components"
import Quickshell
import QtQuick
import QtQuick.Layouts

// Month grid, Monday first. Navigating never moves today, so the current day
// stays highlighted only when its own month is on screen.
ColumnLayout {
    id: cal

    // The system locale, not a fixed one: month and day names follow LANG.
    readonly property var locale: Qt.locale()

    // Follows the wall clock, so the highlight moves on after midnight. The
    // integers only notify when the day actually changes.
    readonly property int todayYear: clock.date.getFullYear()
    readonly property int todayMonth: clock.date.getMonth()
    readonly property int todayDay: clock.date.getDate()

    // True until the user pages away; a view left on the current month then
    // follows it across the month boundary.
    property bool followToday: true

    property int viewYear: todayYear
    property int viewMonth: todayMonth

    readonly property date viewDate: new Date(viewYear, viewMonth, 1)
    // Date.getDay() is Sunday-based; shift so Monday is column 0.
    readonly property int leadingBlanks: (viewDate.getDay() + 6) % 7
    readonly property int daysInMonth: new Date(viewYear, viewMonth + 1, 0).getDate()

    function shiftMonth(delta) {
        followToday = false;
        const d = new Date(viewYear, viewMonth + delta, 1);
        viewYear = d.getFullYear();
        viewMonth = d.getMonth();
    }

    function resetToToday() {
        followToday = true;
        viewYear = todayYear;
        viewMonth = todayMonth;
    }

    onTodayMonthChanged: if (followToday) resetToToday()
    onTodayYearChanged: if (followToday) resetToToday()

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    spacing: Theme.space(3)

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space(2)

        Text {
            Layout.fillWidth: true
            text: cal.viewDate.toLocaleString(cal.locale, "MMMM yyyy")
            color: Theme.textPrimary
            font: Theme.h2
        }

        IconButton {
            glyph: "‹"
            onActivated: cal.shiftMonth(-1)
        }

        IconButton {
            glyph: "󰃭"
            onActivated: cal.resetToToday()
        }

        IconButton {
            glyph: "›"
            onActivated: cal.shiftMonth(1)
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 7
        columnSpacing: Theme.space(1)
        rowSpacing: Theme.space(1)

        Repeater {
            model: 7

            Text {
                required property int index

                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: cal.locale.standaloneDayName((index + 1) % 7, Locale.ShortFormat)
                color: Theme.textMuted
                font: Theme.label
            }
        }

        Repeater {
            model: 42

            Item {
                required property int index

                readonly property int day: index - cal.leadingBlanks + 1
                readonly property bool inMonth: day >= 1 && day <= cal.daysInMonth
                readonly property bool isToday: inMonth
                    && day === cal.todayDay
                    && cal.viewMonth === cal.todayMonth
                    && cal.viewYear === cal.todayYear

                Layout.fillWidth: true
                implicitHeight: Theme.space(9)

                Rectangle {
                    anchors.centerIn: parent
                    width: Theme.space(7)
                    height: Theme.space(7)
                    color: parent.isToday ? Theme.accent : "transparent"
                }

                Text {
                    anchors.centerIn: parent
                    visible: parent.inMonth
                    text: parent.day
                    color: parent.isToday ? Theme.onAccent : Theme.textSecondary
                    font: parent.isToday ? Theme.h3 : Theme.body
                }
            }
        }
    }
}
