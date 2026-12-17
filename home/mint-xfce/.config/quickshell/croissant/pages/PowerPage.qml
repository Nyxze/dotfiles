import ".."
import "../components"
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page

    // Lock and Suspend are recoverable; the rest end the session or the
    // machine, so they ask twice.
    readonly property var actions: [
        { glyph: "󰌾", label: "Lock", command: [Quickshell.env("HOME") + "/.local/scripts/i3-lock"] },
        { glyph: "󰒲", label: "Suspend", command: ["systemctl", "suspend"] },
        { glyph: "󰗽", label: "Log out", command: ["xfce4-session-logout"], confirmLabel: "Log out?" },
        { glyph: "󰜉", label: "Restart", command: ["systemctl", "reboot"], confirmLabel: "Restart?" },
        { glyph: "󰐥", label: "Shut down", command: ["systemctl", "poweroff"], confirmLabel: "Shut down?" }
    ]

    property string failure: ""
    property string lastAction: ""

    spacing: Theme.space(4)

    Process {
        id: runner

        onExited: exitCode => {
            if (exitCode !== 0) {
                page.failure = page.lastAction + " failed";
                failureTimer.restart();
            }
        }
    }

    Timer {
        id: failureTimer
        interval: 6000
        onTriggered: page.failure = ""
    }

    Section {
        Layout.fillWidth: true
        title: "Session"
        Repeater {
            model: page.actions
            ListRow {
                required property var modelData
                Layout.fillWidth: true
                glyph: modelData.glyph
                label: modelData.label
                confirm: modelData.confirmLabel !== undefined
                confirmLabel: modelData.confirmLabel || ""
                onActivated: {
                    if (runner.running)
                        return;
                    page.failure = "";
                    page.lastAction = modelData.label;
                    runner.command = modelData.command;
                    runner.running = true;
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: page.failure !== ""
        text: page.failure
        color: Theme.danger
        font: Theme.bodySmall
        wrapMode: Text.Wrap
    }
}
