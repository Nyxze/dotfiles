pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Resolves the screen a panel should open on: the output holding i3's focused
// workspace. Several panels may ask at once, so callbacks are queued and all of
// them are answered by whichever query finishes first.
Singleton {
    id: root

    property var queue: []

    function resolve(callback) {
        queue = queue.concat([callback]);
        watchdog.restart();
        focusedOutput.running = true;
    }

    function isInternal(screen) {
        return /^(eDP|LVDS|DSI)/i.test(screen.name || "");
    }

    function fallbackScreen() {
        const screens = Quickshell.screens;
        if (!screens.length)
            return null;
        return screens.find(candidate => !root.isInternal(candidate)) || screens[0];
    }

    function screenFor(workspace) {
        if (!workspace)
            return fallbackScreen();
        const byName = Quickshell.screens.find(candidate => candidate.name === workspace.output);
        if (byName)
            return byName;
        const rect = workspace.rect;
        if (rect) {
            const cx = rect.x + rect.width / 2;
            const cy = rect.y + rect.height / 2;
            const byRect = Quickshell.screens.find(candidate => cx >= candidate.x && cx < candidate.x + candidate.width
                && cy >= candidate.y && cy < candidate.y + candidate.height);
            if (byRect)
                return byRect;
        }
        return fallbackScreen();
    }

    function drain(screen) {
        watchdog.stop();
        const callbacks = queue;
        queue = [];
        for (const callback of callbacks)
            callback(screen);
    }

    Process {
        id: focusedOutput
        command: ["i3-msg", "-t", "get_workspaces", "-r"]

        stdout: StdioCollector {
            onStreamFinished: {
                let workspace = null;
                try {
                    workspace = JSON.parse(this.text).find(candidate => candidate.focused) || null;
                } catch (error) {
                    console.warn("FocusedScreen: could not read focused i3 output:", error);
                }
                root.drain(root.screenFor(workspace));
            }
        }

        onExited: exitCode => {
            if (exitCode !== 0)
                root.drain(root.fallbackScreen());
        }
    }

    // i3-msg missing or hung: never leave a panel waiting for an answer.
    Timer {
        id: watchdog
        interval: 1500
        onTriggered: root.drain(root.fallbackScreen())
    }
}
