import ".."
import "../components"
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page

    readonly property var actions: [
        { glyph: "󰌾", label: "Lock", command: [Quickshell.env("HOME") + "/.local/scripts/i3-lock"] },
        { glyph: "󰒲", label: "Suspend", command: ["systemctl", "suspend"] },
        { glyph: "󰗽", label: "Log out", command: ["xfce4-session-logout"] },
        { glyph: "󰜉", label: "Restart", command: ["systemctl", "reboot"] },
        { glyph: "󰐥", label: "Shut down", command: ["systemctl", "poweroff"] }
    ]

    spacing: Theme.space(4)
    Process { id: runner }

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
                onActivated: { runner.command = modelData.command; runner.running = true; }
            }
        }
    }
}
