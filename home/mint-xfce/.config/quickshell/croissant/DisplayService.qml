pragma Singleton

import Quickshell
import Quickshell.Io

// Screen layout through RandR. Xfce keeps its own display settings for
// resolution and scale; this is the quick switch between the four layouts.
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.local/scripts/i3-displays"
    readonly property var known: ["extend", "mirror", "external", "internal"]

    property string mode: "extend"
    property bool busy: false

    function label(name) {
        switch (name) {
        case "mirror":
            return "Mirror";
        case "external":
            return "External only";
        case "internal":
            return "Internal only";
        default:
            return "Extend";
        }
    }

    function refresh() {
        query.running = true;
    }

    function setMode(name) {
        if (root.busy || !root.known.includes(name))
            return;
        root.busy = true;
        setter.command = [root.script, name];
        setter.running = true;
    }

    Process {
        id: query
        command: [root.script, "status"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                const value = this.text.trim();
                if (root.known.includes(value))
                    root.mode = value;
            }
        }
    }

    Process {
        id: setter
        onExited: {
            root.busy = false;
            root.refresh();
        }
    }
}
