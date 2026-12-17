import ".."
import "../components"
import QtQuick
import QtQuick.Layouts

GridLayout {
    id: tiles

    readonly property var connectedDevice: BluetoothService.connected.length > 0 ? BluetoothService.connected[0] : null
    // Switching the adapter off drops whatever is connected — a headset in
    // the middle of a call — so with a device up the first click only asks.
    property bool bluetoothArmed: false

    signal pageRequested(string page)

    columns: 2
    columnSpacing: 10
    rowSpacing: 10

    Timer {
        id: bluetoothDisarm

        interval: 3000
        onTriggered: tiles.bluetoothArmed = false
    }

    Tile {
        Layout.fillWidth: true

        glyph: NetworkService.glyph
        label: "Network"
        sublabel: NetworkService.status
        caption: NetworkService.rateCaption
        // The rail says what a click toggles, the radio, not whether the
        // internet happens to answer.
        active: NetworkService.wifiEnabled
        expandable: true

        onToggled: NetworkService.toggleWifi()
        onExpanded: tiles.pageRequested("network")
    }

    Tile {
        Layout.fillWidth: true

        glyph: BluetoothService.enabled ? "󰂯" : "󰂲"
        label: "Bluetooth"
        sublabel: {
            if (tiles.bluetoothArmed)
                return "Turn off?";
            if (!BluetoothService.adapter)
                return "No adapter";
            if (!BluetoothService.enabled)
                return "Off";
            if (BluetoothService.discovering)
                return "Scanning…";
            return tiles.connectedDevice ? BluetoothService.label(tiles.connectedDevice) : "Not connected";
        }
        sublabelColor: tiles.bluetoothArmed ? Theme.danger : Theme.textMuted
        active: BluetoothService.enabled
        expandable: true

        onHasCursorChanged: if (!hasCursor)
            tiles.bluetoothArmed = false
        onToggled: {
            if (BluetoothService.enabled && tiles.connectedDevice && !tiles.bluetoothArmed) {
                tiles.bluetoothArmed = true;
                bluetoothDisarm.restart();
                return;
            }
            tiles.bluetoothArmed = false;
            bluetoothDisarm.stop();
            BluetoothService.toggleAdapter();
        }
        onExpanded: tiles.pageRequested("bluetooth")
    }

    Tile {
        Layout.fillWidth: true

        glyph: NotificationService.doNotDisturb ? "󰂛" : "󰂚"
        label: "Do not disturb"
        sublabel: {
            if (NotificationService.doNotDisturb)
                return "Toasts muted";
            const count = NotificationService.historyIds.length;
            return count === 0 ? "Nothing waiting" : count + " waiting";
        }
        active: NotificationService.doNotDisturb

        onToggled: NotificationService.doNotDisturb = !NotificationService.doNotDisturb
    }

    Tile {
        Layout.fillWidth: true

        glyph: "󰓅"
        label: "TLP"
        // Absent on systems without TLP (Mint): a tile that cannot act is hidden.
        visible: TlpService.available
        sublabel: TlpService.lastError !== "" ? TlpService.lastError : TlpService.mode
        sublabelColor: TlpService.lastError !== "" ? Theme.danger : Theme.textMuted
        active: !TlpService.onBattery

        onToggled: TlpService.toggle()
    }
}
