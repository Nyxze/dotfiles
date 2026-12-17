import ".."
import "../components"
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page

    // The network waiting on a passphrase, by name: the network objects and
    // the delegates holding them can both be replaced underneath a scan.
    property string prompting: ""
    // Connection errors by network name, each shown only under the network
    // that failed and dropped after 8 s: { name: { text, at } }.
    property var failures: ({})

    function setFailure(name, text) {
        const next = Object.assign({}, failures);
        if (text === "")
            delete next[name];
        else
            next[name] = { text: text, at: Date.now() };
        failures = next;
    }

    function pruneFailures() {
        const now = Date.now();
        const next = {};
        let changed = false;
        for (const name in failures) {
            if (now - failures[name].at < 8000)
                next[name] = failures[name];
            else
                changed = true;
        }
        if (changed)
            failures = next;
    }

    function activate(network) {
        setFailure(network.name, "");
        prompting = "";
        if (network.stateChanging)
            return;
        // The row asks before this runs: connected rows take confirm.
        if (network.connected) {
            network.disconnect();
            return;
        }
        // A saved network already has its secret; an open one needs none.
        if (network.known || !NetworkService.secured(network)) {
            network.connect();
            return;
        }
        prompting = network.name;
    }

    function describe(network) {
        if (network.stateChanging)
            return ConnectionState.toString(network.state).toLowerCase() + "…";
        if (network.connected)
            return "connected";
        if (network.known)
            return "saved";
        return NetworkService.securityLabel(network);
    }

    function groupTitle(index) {
        const names = NetworkService.networkNames;
        const map = NetworkService.networkByName;
        const here = map[names[index]] ? map[names[index]].known : false;
        const before = index > 0 ? map[names[index - 1]] : null;
        if (before && before.known === here)
            return "";
        return here ? "Saved" : "Available";
    }

    function pillLabel(options, key) {
        const match = options.find(o => o.key === key);
        return match ? match.label : key;
    }

    spacing: Theme.space(4)

    // Scanning and the detail probes both cost power, so both run only while
    // this page is on screen.
    Component.onCompleted: {
        NetworkService.setScanning(true);
        NetworkService.setPolling(true);
    }
    Component.onDestruction: {
        NetworkService.setScanning(false);
        NetworkService.setPolling(false);
    }

    Timer {
        interval: 1000
        repeat: true
        running: Object.keys(page.failures).length > 0
        onTriggered: page.pruneFailures()
    }

    PageHeader {
        Layout.fillWidth: true
        glyph: NetworkService.glyph
        title: {
            if (NetworkService.active)
                return NetworkService.linkDetail
                    ? NetworkService.active.name + " (" + NetworkService.linkDetail + ")"
                    : NetworkService.active.name;
            if (NetworkService.wiredUp)
                return NetworkService.linkDetail
                    ? "Ethernet (" + NetworkService.linkDetail + ")"
                    : "Ethernet";
            return "Not connected";
        }
        subtitle: NetworkService.reach.toUpperCase()
        dimmed: !NetworkService.active && !NetworkService.wiredUp

        IconButton {
            enabled: NetworkService.wifiEnabled
            opacity: enabled ? 1 : 0.4
            glyph: "󰑐"
            onActivated: {
                NetworkService.setScanning(false);
                NetworkService.setScanning(true);
            }
        }

        ToggleSwitch {
            checked: NetworkService.wifiEnabled
            onToggled: NetworkService.toggleWifi()
        }
    }

    DetailGrid {
        Layout.fillWidth: true
        visible: NetworkService.active !== null || NetworkService.wiredUp
        entries: [
            { label: "Ping", value: NetworkService.formatLatency(NetworkService.latency) },
            { label: "Loss", value: NetworkService.formatLoss(NetworkService.packetLoss) },
            { label: "Down", value: NetworkService.formatRate(NetworkService.rxRate) },
            { label: "Up", value: NetworkService.formatRate(NetworkService.txRate) },
            { label: "Received", value: NetworkService.formatBytes(NetworkService.rxTotal) },
            { label: "Sent", value: NetworkService.formatBytes(NetworkService.txTotal) },
            { label: "IP", value: NetworkService.ipv4 || "—", copy: NetworkService.ipv4 !== "" },
            { label: "Gateway", value: NetworkService.gateway || "—", copy: NetworkService.gateway !== "" }
        ]
    }

    Section {
        Layout.fillWidth: true
        visible: NetworkService.wired !== null
        title: "Wired"

        ListRow {
            Layout.fillWidth: true
            label: NetworkService.wired ? NetworkService.wired.name : ""
            trailing: {
                if (!NetworkService.wired)
                    return "";
                if (!NetworkService.wired.hasLink)
                    return "unplugged";
                return NetworkService.wired.connected
                    ? NetworkService.wired.linkSpeed + " Mb/s"
                    : "disconnected";
            }
            selected: NetworkService.wiredUp
            confirm: NetworkService.wiredUp
            confirmLabel: "Disconnect?"
            onActivated: {
                if (NetworkService.wiredUp)
                    NetworkService.wired.disconnect();
            }
        }
    }

    Section {
        Layout.fillWidth: true
        title: "Band"
        visible: NetworkService.bandAvailable.length > 1

        PillRow {
            id: bandPills

            Layout.fillWidth: true
            // Pinning a band reassociates and takes several seconds.
            enabled: !NetworkService.busy
            options: [{ key: "auto", label: "Auto" }].concat(
                NetworkService.bandAvailable.map(b => ({ key: b, label: b + " GHz" })))
            current: NetworkService.bandSelected
            onPicked: key => NetworkService.setBand(key)
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            text: {
                if (NetworkService.pendingKind === "band")
                    return "Switching to " + page.pillLabel(bandPills.options, NetworkService.pendingValue) + "…";
                return NetworkService.errorKind === "band" ? NetworkService.lastError : "";
            }
            wrapMode: Text.Wrap
            color: NetworkService.pendingKind === "band" ? Theme.textMuted : Theme.danger
            font: Theme.bodySmall
        }
    }

    Section {
        Layout.fillWidth: true
        title: "DNS"
        // Only the active Wi-Fi profile can be rewritten, not a wired one.
        visible: NetworkService.active !== null

        PillRow {
            id: dnsPills

            Layout.fillWidth: true
            enabled: !NetworkService.busy
            options: [
                { key: "dhcp", label: "DHCP" },
                { key: "cloudflare", label: "Cloudflare" },
                { key: "google", label: "Google" },
                { key: "quad9", label: "Quad9" }
            ]
            current: NetworkService.dns
            onPicked: key => NetworkService.setDns(key)
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            text: {
                if (NetworkService.pendingKind === "dns")
                    return "Switching to " + page.pillLabel(dnsPills.options, NetworkService.pendingValue) + "…";
                return NetworkService.errorKind === "dns" ? NetworkService.lastError : "";
            }
            wrapMode: Text.Wrap
            color: NetworkService.pendingKind === "dns" ? Theme.textMuted : Theme.danger
            font: Theme.bodySmall
        }
    }

    // No section title: the Saved/Available headings inside the list already
    // label it, and two stacked headers read as a mistake.
    Section {
        Layout.fillWidth: true
        visible: NetworkService.wifi !== null

        Text {
            Layout.fillWidth: true
            visible: !NetworkService.wifiEnabled
            text: "Wi-Fi is off"
            color: Theme.line
            font: Theme.body
        }

        Text {
            Layout.fillWidth: true
            visible: NetworkService.wifiEnabled && NetworkService.networkNames.length === 0
            text: "Scanning…"
            color: Theme.line
            font: Theme.body
        }

        Repeater {
            // Names, not objects: this only changes when the set of networks
            // or their order does, so a scan updates rows in place instead of
            // rebuilding them under the pointer.
            model: NetworkService.wifiEnabled ? NetworkService.networkNames : []

            ColumnLayout {
                id: entry

                required property var modelData
                required property int index

                readonly property string name: modelData
                readonly property var network: NetworkService.networkByName[name] || null
                readonly property bool prompting: page.prompting === name
                readonly property var failure: page.failures[name] || null

                Layout.fillWidth: true
                spacing: Theme.space(1)
                visible: network !== null

                Connections {
                    target: entry.network

                    function onConnectionFailed(reason) {
                        page.setFailure(entry.name, ConnectionFailReason.toString(reason));
                        if (reason === ConnectionFailReason.NoSecrets)
                            page.prompting = entry.name;
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.space(1)
                    text: page.groupTitle(entry.index)
                    visible: text !== ""
                    color: Theme.textMuted
                    font: Theme.label
                }

                ListRow {
                    Layout.fillWidth: true
                    glyph: entry.network ? NetworkService.signalGlyph(entry.network.signalStrength) : ""
                    label: entry.name
                    trailing: entry.network ? page.describe(entry.network) : ""
                    selected: entry.network ? entry.network.connected : false
                    confirm: entry.network ? entry.network.connected : false
                    confirmLabel: "Disconnect?"
                    actionGlyph: entry.network && entry.network.known && !entry.network.connected ? "󰅖" : ""
                    onActivated: if (entry.network)
                        page.activate(entry.network)
                    onActionActivated: if (entry.network)
                        entry.network.forget()
                }

                PasswordField {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.space(3)
                    Layout.rightMargin: Theme.space(3)
                    visible: entry.prompting
                    autoFocus: true
                    placeholder: "Passphrase for " + entry.name

                    onAccepted: value => {
                        page.prompting = "";
                        if (entry.network)
                            entry.network.connectWithPsk(value);
                    }
                    onCancelled: page.prompting = ""
                }

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.space(3)
                    visible: entry.failure !== null
                    text: entry.failure ? entry.failure.text : ""
                    wrapMode: Text.Wrap
                    color: Theme.danger
                    font: Theme.bodySmall
                }
            }
        }
    }
}
