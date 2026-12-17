pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick

// TLP rather than power-profiles-daemon, so UPower.PowerProfiles reports
// nothing on this machine. tlp-stat reads the mode without root; switching it
// goes through pkexec and will ask for a password.
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.local/scripts/tlp-ctl"

    // True only when tlp-stat exists; probed once at startup.
    property bool probed: false
    property bool available: false

    // What tlp-stat printed, kept as the sublabel. It is not parsed for the
    // power source: TLP 1.11 prints "performance/PRF", with no "bat" in it.
    property string mode: "…"

    // Set by the sidebar while it is open. The mode is re-read on opening and
    // every half minute after that, never while the panel is closed.
    property bool watching: false

    onWatchingChanged: if (watching)
        refresh()

    // Short message for the last failed or cancelled switch; clears itself.
    property string lastError: ""

    // The machine runs on its battery: UPower knows, tlp-stat does not say.
    readonly property bool onBattery: UPower.onBattery

    // tlp-stat appends "(manual)" once a mode has been forced; without it
    // TLP is still switching on AC/battery by itself.
    readonly property bool manual: mode.includes("(manual)")

    // The battery side of a forced mode, across old ("battery", "powersave/BAT")
    // and new ("power-saver/SAV") TLP spellings.
    readonly property bool modeIsBattery: /^(battery|bat\b|powersave|power-saver)|\/(bat|sav)/i.test(mode)

    // Which side the machine is effectively on: the forced mode if there is
    // one, otherwise whatever the power source selected.
    readonly property bool effectiveBattery: manual ? modeIsBattery : onBattery

    function matches(name) {
        if (name === "auto")
            return !manual;
        return manual && (name === "bat" ? modeIsBattery : !modeIsBattery);
    }

    function refresh() {
        if (available && !query.running)
            query.running = true;
    }

    function toggle() {
        setMode(effectiveBattery ? "ac" : "bat");
    }

    function setMode(name) {
        if (!available || setter.running)
            return;
        setter.command = [script, "set", name];
        setter.running = true;
    }

    function fail(message) {
        lastError = message;
        errorTimer.restart();
    }

    Process {
        id: probe
        command: ["sh", "-c", "command -v tlp-stat >/dev/null 2>&1 && echo yes || echo no"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                root.available = this.text.trim() === "yes";
                root.probed = true;
                if (root.available)
                    root.refresh();
                else
                    root.mode = "unavailable";
            }
        }
    }

    Process {
        id: query
        command: ["tlp-stat", "-m"]

        stdout: StdioCollector {
            onStreamFinished: root.mode = this.text.trim() || "unknown"
        }
    }

    Process {
        id: setter

        onExited: exitCode => {
            if (exitCode === 126)
                root.fail("Authentication cancelled");
            else if (exitCode === 127)
                root.fail("Authentication failed");
            else if (exitCode !== 0)
                root.fail("Could not change power mode");
            root.refresh();
        }
    }

    Timer {
        id: errorTimer
        interval: 6000
        onTriggered: root.lastError = ""
    }

    Timer {
        interval: 30000
        running: root.available && root.watching
        repeat: true
        onTriggered: root.refresh()
    }
}
