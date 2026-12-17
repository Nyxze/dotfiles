import ".."
import "../components"
import Quickshell
import QtQuick
import QtQuick.Layouts

// Xfce's notification daemon keeps its own notifications and Croissant cannot
// read them, so the page offers its settings instead of claiming "empty".
ColumnLayout {
    id: page

    spacing: Theme.space(3)

    ListRow {
        Layout.fillWidth: true
        glyph: "󰒓"
        label: "Notification settings"
        onActivated: Quickshell.execDetached(["xfce4-notifyd-config"])
    }
}
