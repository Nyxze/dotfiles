pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The system menu script, seen from the sidebar header. It lives in
// ~/.local/scripts and works on both profiles, so nothing here knows about a
// compositor.
//
// Whether it is installed is read only on demand: when the sidebar opens. There
// is no free-running timer, so a closed panel costs nothing.
Singleton {
    id: root

    // Set by the sidebar while it is open. Opening reads the state once.
    property bool watching: false

    property bool menuFound: false

    // Resolve a tool next to the user's scripts first, then on PATH: the
    // session that starts Quickshell does not always have ~/.local/scripts on
    // its PATH. Arguments after the tool name pass through untouched, and the
    // first one is a delay in seconds.
    readonly property string launcher: 'sleep "$1"; shift; t="$1"; shift; b="$HOME/.local/scripts/$t"; '
        + '[ -x "$b" ] || b=$(command -v "$t") || exit 127; exec "$b" "$@"'

    property bool again: false

    function launch(tool, args, delay) {
        Quickshell.execDetached(["sh", "-c", launcher, "sh", String(delay || 0), tool].concat(args || []));
    }

    function refresh() {
        if (probe.running)
            again = true;
        else
            probe.running = true;
    }

    // The sidebar closes first; the delay keeps it out of the way of the menu.
    function menu() {
        if (menuFound)
            launch("croissant-menu", [], 0.15);
    }

    onWatchingChanged: if (watching)
        refresh()

    Process {
        id: probe

        command: ["sh", "-c", 'd="$HOME/.local/scripts"\n'
            + 'if [ -x "$d/croissant-menu" ] || command -v croissant-menu >/dev/null; then echo menu=yes; else echo menu=no; fi']

        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of this.text.split("\n")) {
                    if (line.trim().toLowerCase() === "menu=yes")
                        root.menuFound = true;
                    else if (line.trim().toLowerCase() === "menu=no")
                        root.menuFound = false;
                }
            }
        }

        onExited: {
            if (root.again) {
                root.again = false;
                probe.running = true;
            }
        }
    }
}
