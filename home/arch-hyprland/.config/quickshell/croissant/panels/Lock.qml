import ".."
import "../components"
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import QtQuick

Scope {
    id: root

    readonly property bool locked: session.locked

    // The machine's name, read once: the greeter prints it under the user.
    readonly property string host: hostFile.loaded ? hostFile.text().trim() : ""

    FileView {
        id: hostFile

        path: "/etc/hostname"
    }

    property string wallpaperPath: Quickshell.env("HOME") + "/.config/theme/wallpapers/blackhole.jpg"

    function fileUrl(path: string): url {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    Process {
        id: wallpaperQuery

        running: true
        command: [Quickshell.env("HOME") + "/.local/scripts/croissant-wallpaper", "path"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path !== "")
                    root.wallpaperPath = path;
            }
        }
    }

    property bool busy: false

    // PAM does not take the password with the request: it starts a
    // conversation and asks for it afterwards, so it waits here in between.
    property string pending: ""

    // Raised when an attempt fails, so every surface clears its own well.
    signal rejected

    function lock() {
        if (session.locked)
            return;
        wallpaperQuery.running = true;
        session.locked = true;
    }

    function authenticate(password) {
        if (root.busy || password === "")
            return;

        root.busy = true;
        root.pending = password;

        if (!pam.start()) {
            root.busy = false;
            root.pending = "";
            root.rejected();
        }
    }

    PamContext {
        id: pam

        // The stock login stack, rather than a file of our own under
        // /etc/pam.d: one less root-owned thing to install for no gain.
        config: "login"

        onPamMessage: {
            if (pam.responseRequired) {
                pam.respond(root.pending);
                root.pending = "";
                return;
            }
        }

        onCompleted: result => {
            root.busy = false;
            root.pending = "";

            if (result === PamResult.Success) {
                session.locked = false;
                return;
            }

            root.rejected();
        }

        onError: {
            root.busy = false;
            root.pending = "";
            root.rejected();
        }
    }

    WlSessionLock {
        id: session

        WlSessionLockSurface {
            color: Theme.bgDeep

            Image {
                anchors.fill: parent
                source: root.fileUrl(root.wallpaperPath)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }

            Column {
                anchors.centerIn: parent
                width: Theme.space(130)
                spacing: Theme.space(10)

                Column {
                    width: parent.width
                    spacing: Theme.space(1)

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: clock.date.toLocaleString(Qt.locale(), "h:mm AP")
                        color: Theme.textPrimary
                        style: Text.Outline
                        styleColor: Theme.bgDeep
                        font: Theme.clock
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDate(clock.date, "dddd d MMMM")
                        color: Theme.textSecondary
                        style: Text.Outline
                        styleColor: Theme.bgDeep
                        font: Theme.label
                    }
                }

                Item {
                    width: parent.width
                    height: plate.height

                    ChamferedRect {
                        id: plate

                        width: parent.width
                        height: body.height + Theme.space(12)
                        topLeft: true
                        bottomRight: true
                        chamfer: Theme.space(2)
                        color: Theme.bgPanel
                        borderColor: Theme.line
                        borderWidth: Theme.border
                    }

                    Column {
                        id: body

                        anchors.horizontalCenter: plate.horizontalCenter
                        y: Theme.space(6)
                        width: plate.width - Theme.space(12)
                        spacing: Theme.space(5)

                        // Who and where, as the greeter says it.
                        Column {
                            width: parent.width
                            spacing: Theme.space(1)

                            Text {
                                text: Quickshell.env("USER")
                                color: Theme.textPrimary
                                font: Theme.h2
                            }

                            Text {
                                text: root.host
                                visible: text !== ""
                                color: Theme.textMuted
                                font: Theme.micro
                            }
                        }

                        LoginWell {
                            id: well

                            width: parent.width
                            busy: root.busy
                            onAccepted: value => root.authenticate(value)

                            Component.onCompleted: focusInput()
                        }
                    }
                }
            }

            Connections {
                target: root

                function onRejected() {
                    well.clear();
                    well.focusInput();
                }
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
}
