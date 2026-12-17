import ".."
import "../components"
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    spacing: Theme.space(4)

    // Scanning drains the battery, so it only runs while this page is shown.
    Component.onCompleted: BluetoothService.setDiscovering(true)
    Component.onDestruction: BluetoothService.setDiscovering(false)

    PageHeader {
        Layout.fillWidth: true
        glyph: BluetoothService.enabled ? "󰂯" : "󰂲"
        title: {
            if (!BluetoothService.adapter)
                return "No adapter";
            if (!BluetoothService.enabled)
                return "Bluetooth off";
            return BluetoothService.adapter.name;
        }
        subtitle: {
            if (BluetoothService.discovering)
                return "SCANNING…";
            const n = BluetoothService.connected.length;
            return n > 0 ? n + " CONNECTED" : "";
        }
        dimmed: !BluetoothService.enabled

        IconButton {
            glyph: "󰑐"
            enabled: BluetoothService.enabled
            opacity: enabled ? 1 : 0.4
            onActivated: {
                BluetoothService.setDiscovering(false);
                BluetoothService.setDiscovering(true);
            }
        }

        ToggleSwitch {
            checked: BluetoothService.enabled
            onToggled: BluetoothService.toggleAdapter()
        }
    }

    // Each list draws from addresses that change only with membership or
    // order, so a scan finding a new device does not rebuild the rows.
    Section {
        Layout.fillWidth: true
        title: "Connected"
        visible: BluetoothService.connectedAddresses.length > 0

        Repeater {
            model: BluetoothService.connectedAddresses

            DeviceRow {
                // Disconnecting a headset mid-call is not a one-click thing.
                confirm: device !== null && device.connected
                confirmLabel: "Disconnect?"
                actionGlyph: "󰅖"
            }
        }
    }

    Section {
        Layout.fillWidth: true
        title: "Paired"
        visible: BluetoothService.pairedAddresses.length > 0

        Repeater {
            model: BluetoothService.pairedAddresses

            DeviceRow {
                actionGlyph: "󰅖"
            }
        }
    }

    Section {
        Layout.fillWidth: true
        title: "Available"
        visible: BluetoothService.discoveredAddresses.length > 0

        Repeater {
            model: BluetoothService.discoveredAddresses

            DeviceRow {}
        }
    }

    Text {
        Layout.fillWidth: true
        visible: BluetoothService.enabled && BluetoothService.connected.length === 0
            && BluetoothService.paired.length === 0 && BluetoothService.discovered.length === 0
        text: "No device"
        color: Theme.line
        font: Theme.body
    }

    component DeviceRow: ListRow {
        required property var modelData

        readonly property var device: BluetoothService.byAddress[modelData] || null

        Layout.fillWidth: true
        visible: device !== null
        glyph: device ? BluetoothService.glyph(device) : ""
        label: device ? BluetoothService.label(device) : ""
        trailing: device ? BluetoothService.statusOf(device) : ""
        selected: device ? device.connected : false
        // The forget target asks twice by default (actionConfirm).
        onActionActivated: if (device)
            BluetoothService.forget(device)
        onActivated: if (device)
            BluetoothService.activate(device)
    }
}
