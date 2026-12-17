pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Host facts for the sidebar head: who and where, how long it has been up and
// how busy it is. Read from /proc, once when the panel opens and then every
// half minute while it stays open. Nothing runs while it is closed.
Singleton {
    id: root

    // Set by the sidebar while it is open.
    property bool watching: false

    readonly property string user: Quickshell.env("USER") || ""
    property string host: ""
    property real uptimeSeconds: -1
    property string load: ""

    readonly property string identity: host !== "" ? user + "@" + host : user

    // "12m", "3h 12m", "2d 4h": two units at most, the way a status bar reads.
    readonly property string uptime: {
        if (uptimeSeconds < 0)
            return "";
        const minutes = Math.floor(uptimeSeconds / 60);
        const days = Math.floor(minutes / 1440);
        const hours = Math.floor((minutes % 1440) / 60);
        if (days > 0)
            return days + "d " + hours + "h";
        if (hours > 0)
            return hours + "h " + (minutes % 60) + "m";
        return minutes + "m";
    }

    function refresh() {
        if (!reader.running)
            reader.running = true;
    }

    onWatchingChanged: if (watching)
        refresh()

    Timer {
        interval: 30000
        repeat: true
        running: root.watching
        onTriggered: root.refresh()
    }

    Process {
        id: reader

        command: ["sh", "-c", 'read u _ < /proc/uptime; read l _ < /proc/loadavg; read h < /proc/sys/kernel/hostname; echo "$u $l $h"']

        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.trim().split(/\s+/);
                if (parts.length < 3)
                    return;
                const up = parseFloat(parts[0]);
                root.uptimeSeconds = isNaN(up) ? -1 : up;
                root.load = parts[1];
                root.host = parts[2];
            }
        }
    }
}
