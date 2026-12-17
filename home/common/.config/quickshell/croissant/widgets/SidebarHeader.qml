import ".."
import "../components"
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

// The head of the panel: who and where with the system menu beside it, how the
// host is doing, then the clock on the left and the battery on the right. The
// clock and the battery are shortcuts into the detail pages that would
// otherwise need a tile of their own.
ColumnLayout {
    id: header

    readonly property var locale: Qt.locale("fr_FR")
    readonly property var battery: UPower.displayDevice
    readonly property bool charging: battery
        && (battery.state === UPowerDeviceState.Charging
            || battery.state === UPowerDeviceState.FullyCharged)

    // False while the panel is closed, so the clock stops waking the shell.
    property bool active: true

    signal pageRequested(string page)
    signal menuRequested

    function humanise(seconds) {
        if (!seconds || seconds <= 0)
            return "";
        const hours = Math.floor(seconds / 3600);
        const minutes = Math.round((seconds % 3600) / 60);
        return hours > 0 ? `${hours} h ${minutes} min` : `${minutes} min`;
    }

    spacing: Theme.space(2)

    SystemClock {
        id: clock
        enabled: header.active
        precision: SystemClock.Minutes
    }

    // Identity row: who and where, with the system menu at the far end.
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space(2)

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: StatsService.identity
            elide: Text.ElideRight
            color: Theme.textPrimary
            font: Theme.h3
        }

        Item {
            id: menuStop

            readonly property bool usable: ToolsService.menuFound
            readonly property bool navigable: usable
            readonly property bool hasCursor: Cursor.item === menuStop

            function navActivate() {
                if (usable)
                    header.menuRequested();
            }

            Layout.alignment: Qt.AlignVCenter
            implicitWidth: menuLabel.implicitWidth + Theme.space(5)
            implicitHeight: Theme.space(7)
            opacity: usable ? 1 : 0.42
            scale: menuMouse.pressed ? 0.96 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.durPress
                    easing.type: Easing.OutCubic
                }
            }

            ChamferedRect {
                anchors.fill: parent
                topLeft: true
                bottomRight: true
                chamfer: 4
                color: Qt.alpha(Theme.accent, menuMouse.pressed ? 0.16 : (menuStop.hasCursor ? 0.08 : 0))
                borderColor: menuStop.hasCursor ? Theme.accent : Theme.line
                borderWidth: menuStop.hasCursor ? Theme.borderEmphasis : Theme.border

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durHover
                    }
                }
            }

            Row {
                id: menuLabel

                anchors.centerIn: parent
                spacing: Theme.space(1)

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰍜"
                    color: menuStop.hasCursor ? Theme.accent : Theme.textSecondary
                    font: Theme.glyphSmall

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.durHover
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Menu"
                    color: menuStop.hasCursor ? Theme.accent : Theme.textSecondary
                    font: Theme.label

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.durHover
                        }
                    }
                }
            }

            MouseArea {
                id: menuMouse

                anchors.fill: parent
                enabled: menuStop.usable
                hoverEnabled: true
                cursorShape: menuStop.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
                onContainsMouseChanged: if (containsMouse)
                    Cursor.claim(menuStop)
                onClicked: menuStop.navActivate()
            }
        }
    }

    // How the host is doing. Read when the panel opens.
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space(3)

        RowLayout {
            spacing: Theme.space(1)
            visible: StatsService.uptime !== ""

            Text {
                Layout.alignment: Qt.AlignBaseline
                text: "UP"
                color: Theme.textMuted
                font: Theme.micro
            }

            Text {
                id: uptimeValue

                Layout.alignment: Qt.AlignBaseline
                text: StatsService.uptime
                color: Theme.textSecondary
                font: Theme.shortcut
            }
        }

        RowLayout {
            spacing: Theme.space(1)
            visible: StatsService.load !== ""

            Text {
                Layout.alignment: Qt.AlignBaseline
                text: "LOAD"
                color: Theme.textMuted
                font: Theme.micro
            }

            Text {
                id: loadValue

                Layout.alignment: Qt.AlignBaseline
                text: StatsService.load
                color: Theme.textSecondary
                font: Theme.shortcut
            }
        }
    }

    // The standing rule between the identity strip and the clock.
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Theme.border
        color: Theme.line
    }

    RowLayout {
        id: clockRow

        Layout.fillWidth: true
        spacing: Theme.space(3)

        // Both halves wrap their column in an Item: a MouseArea placed straight
        // into a Layout would be sized by it instead of covering its siblings.
        Item {
            id: clockStop

            readonly property bool navigable: true
            readonly property bool hasCursor: Cursor.item === clockStop

            function navActivate() {
                header.pageRequested("calendar");
            }

            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBottom
            implicitHeight: clockBlock.implicitHeight

            ColumnLayout {
                id: clockBlock

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 0

                Text {
                    text: clock.date.toLocaleString(header.locale, "HH:mm")
                    color: Theme.textPrimary
                    font: Theme.numeric
                }

                Text {
                    text: clock.date.toLocaleString(header.locale, "dddd d MMMM")
                    color: clockStop.hasCursor ? Theme.accent : Theme.textMuted
                    font: Theme.label
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse) Cursor.item = clockStop
                onClicked: header.pageRequested("calendar")
            }
        }

        Item {
            id: batteryStop

            readonly property bool navigable: true
            readonly property bool hasCursor: Cursor.item === batteryStop

            function navActivate() {
                header.pageRequested("power");
            }

            Layout.alignment: Qt.AlignBottom
            implicitWidth: batteryBlock.implicitWidth
            implicitHeight: batteryBlock.implicitHeight

            ColumnLayout {
                id: batteryBlock

                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 0

                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: Theme.space(2)

                    Text {
                        text: header.charging ? "󰂄" : "󰁹"
                        color: {
                            if (header.charging)
                                return Theme.success;
                            if (!header.battery || header.battery.percentage > 0.15)
                                return batteryStop.hasCursor ? Theme.accent : Theme.textSecondary;
                            return Theme.danger;
                        }
                        font: Theme.glyphSmall
                    }

                    Text {
                        text: header.battery ? Math.round(header.battery.percentage * 100) + "%" : "--"
                        color: batteryStop.hasCursor ? Theme.accent : Theme.textPrimary
                        font: Theme.h3
                    }
                }

                Text {
                    readonly property string remaining: header.battery
                        ? header.humanise(header.charging ? header.battery.timeToFull : header.battery.timeToEmpty)
                        : ""

                    Layout.alignment: Qt.AlignRight
                    text: remaining === ""
                        ? (header.charging ? "On AC" : "")
                        : (header.charging ? remaining + " to full" : remaining + " left")
                    color: Theme.textMuted
                    font: Theme.micro
                }
            }

            MouseArea {
                id: batteryMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse) Cursor.item = batteryStop
                onClicked: header.pageRequested("power")
            }
        }
    }
}
