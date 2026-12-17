pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Xfce owns org.freedesktop.Notifications in this profile (xfce4-notifyd), so
// this service keeps the interface the common code reads without competing for
// the D-Bus name. The only state Croissant can honestly report is Do Not
// Disturb, which lives in xfconf; history stays inside Xfce.
Singleton {
    id: root

    // false when xfconf-query is missing or refuses to answer: the tile must
    // not pretend to control something it cannot.
    property bool managed: true
    property bool doNotDisturb: false
    property var popupIds: []
    property var historyIds: []
    readonly property bool historyAvailable: false

    // Set by the sidebar while it is open. Xfce's own dialog can change the
    // setting behind our back, so it is re-read on opening and while the panel
    // stays open, and never while it is closed.
    property bool watching: false

    onWatchingChanged: if (watching && managed)
        refresh()

    property bool syncing: false

    function notificationFor() { return null; }
    function timeFor() { return 0; }
    function dropPopup() {}
    function dismiss() {}
    function clearHistory() {}

    function refresh() {
        if (!reader.running)
            reader.running = true;
    }

    function apply(value) {
        syncing = true;
        doNotDisturb = value;
        syncing = false;
    }

    onDoNotDisturbChanged: {
        if (syncing || !managed)
            return;
        writer.command = ["xfconf-query", "-c", "xfce4-notifyd", "-p", "/do-not-disturb",
            "-n", "-t", "bool", "-s", doNotDisturb ? "true" : "false"];
        writer.running = true;
    }

    Process {
        id: reader
        // Prints true, false or ERR so the answer arrives on stdout alone. A
        // property that was never written does not exist yet: that is "off",
        // not a failure. A missing xfconf-query is a failure.
        command: ["sh", "-c", "command -v xfconf-query >/dev/null 2>&1 || { echo ERR; exit 0; }; "
            + "v=$(xfconf-query -c xfce4-notifyd -p /do-not-disturb 2>&1) || "
            + "{ case \"$v\" in *\"does not exist\"*) echo false;; *) echo ERR;; esac; exit 0; }; echo \"$v\""]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                const answer = this.text.trim();
                root.managed = answer === "true" || answer === "false";
                root.apply(answer === "true");
            }
        }
    }

    Process {
        id: writer
        // Re-read afterwards so a failed write shows the real state again.
        onExited: root.refresh()
    }

    Timer {
        interval: 20000
        running: root.managed && root.watching
        repeat: true
        onTriggered: root.refresh()
    }
}
