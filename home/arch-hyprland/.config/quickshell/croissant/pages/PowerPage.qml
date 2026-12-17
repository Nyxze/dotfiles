import ".."
import "../components"
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page

    // uwsm owns the session, so logging out means stopping it rather than
    // asking Hyprland to exit under it.
    readonly property var actions: [
        {
            glyph: "󰌾",
            label: "Lock",
            // The shell's own lock screen, with hyprlock as the fallback the
            // keybind and hypridle use too.
            command: ["sh", "-c", "qs -c croissant ipc call lock lock || uwsm app -- hyprlock"]
        },
        {
            glyph: "󰒲",
            label: "Suspend",
            command: ["systemctl", "suspend"]
        },
        {
            glyph: "󰗽",
            label: "Log out",
            command: ["uwsm", "stop"],
            confirmLabel: "Log out?"
        },
        {
            glyph: "󰜉",
            label: "Restart",
            command: ["systemctl", "reboot"],
            confirmLabel: "Restart?"
        },
        {
            glyph: "󰐥",
            label: "Shut down",
            command: ["systemctl", "poweroff"],
            confirmLabel: "Shut down?"
        }
    ]

    readonly property var tlpModes: [
        {
            mode: "auto",
            label: "Automatic"
        },
        {
            mode: "ac",
            label: "Performance"
        },
        {
            mode: "bat",
            label: "Battery saver"
        }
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
        title: "Power mode"

        Repeater {
            model: page.tlpModes

            ListRow {
                required property var modelData

                Layout.fillWidth: true
                label: modelData.label
                selected: TlpService.matches(modelData.mode)
                onActivated: TlpService.setMode(modelData.mode)
            }
        }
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
