import ".."
import "../backdrop"
import "../components"
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import QtQuick

// The lock screen: the same composition as the SDDM greeter — same clock, same
// well, same backdrop — because they are one moment of the session seen from
// either side of it.
//
// The surface is instantiated per screen by the compositor, so everything the
// two copies must agree on (whether PAM is busy, what it last said) lives out
// here and is bound into them.
Scope {
    id: root

    readonly property bool locked: session.locked

    // The materials live beside the palette rather than in the shell, because
    // the greeter is copied from the same directory at install time. A path
    // through the config root would resolve into Quickshell's virtual qs:/
    // space and silently miss.
    readonly property string assets: "file://" + Quickshell.env("HOME") + "/.config/theme/"

    // The machine's name, read once: the greeter prints it under the user.
    readonly property string host: hostFile.loaded ? hostFile.text().trim() : ""

    FileView {
        id: hostFile

        path: "/etc/hostname"
    }

    readonly property string themePath: Quickshell.env("HOME") + "/.config/theme/"
    readonly property string defaultWallpaperPath: themePath + "wallpapers/blackhole.jpg"
    readonly property var cameraPreset: cameraFile.loaded ? JSON.parse(cameraFile.text()) : null
    readonly property string panoramaSource: panoramaFile.loaded ? panoramaFile.text().trim() : ""

    property bool unlocking: false
    property real pullback: 0
    property string wallpaperPath: defaultWallpaperPath
    property var activeWallpapers: ({})
    property bool wallpapersResolved: false

    function fileUrl(path: string): url {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function basename(path: string): string {
        return path.substring(path.lastIndexOf("/") + 1);
    }

    function wallpaperFor(output: string): string {
        return activeWallpapers[output] || wallpaperPath;
    }

    function hasCameraPreset(path: string): bool {
        return cameraPreset !== null && cameraPreset.wallpapers.includes(basename(path));
    }

    FileView {
        id: cameraFile

        path: root.themePath + "blackhole-camera.json"
        printErrors: false
    }

    FileView {
        id: panoramaFile

        path: root.themePath + "scenes/blackhole-panorama.source"
        printErrors: false
    }

    Process {
        id: wallpaperQuery

        command: [Quickshell.env("HOME") + "/.local/scripts/croissant-wallpaper", "path"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path !== "")
                    root.wallpaperPath = path;
            }
        }
    }

    Process {
        id: activeQuery

        command: ["hyprctl", "hyprpaper", "listactive"]
        stdout: StdioCollector {
            onStreamFinished: {
                const wallpapers = {};
                for (const line of text.split("\n")) {
                    const split = line.indexOf(": ");
                    if (split > 0) {
                        const path = line.substring(split + 2).trim();
                        if (path.startsWith("/"))
                            wallpapers[line.substring(0, split)] = path;
                    }
                }
                root.activeWallpapers = wallpapers;
                root.wallpapersResolved = true;
            }
        }
        onExited: root.wallpapersResolved = true
    }

    SequentialAnimation {
        id: revealDesktop

        PauseAnimation { duration: 110 }
        NumberAnimation {
            target: root
            property: "pullback"
            to: 1
            duration: 880
            easing.type: Easing.InOutCubic
        }
        PauseAnimation { duration: 90 }
        ScriptAction { script: session.locked = false }
    }

    property bool busy: false
    property string message: ""
    property color messageColor: Theme.danger

    // PAM does not take the password with the request: it starts a
    // conversation and asks for it afterwards, so it waits here in between.
    property string pending: ""

    // Raised when an attempt fails, so every surface clears its own well.
    signal rejected

    function lock() {
        if (session.locked)
            return;
        root.message = "";
        root.unlocking = false;
        root.pullback = 0;
        root.wallpaperPath = root.defaultWallpaperPath;
        root.activeWallpapers = {};
        root.wallpapersResolved = false;
        cameraFile.reload();
        panoramaFile.reload();
        wallpaperQuery.running = true;
        activeQuery.running = true;
        session.locked = true;
    }

    function authenticate(password) {
        if (root.busy || root.unlocking || password === "")
            return;

        root.busy = true;
        root.message = "";
        root.pending = password;

        if (!pam.start()) {
            root.busy = false;
            root.messageColor = Theme.danger;
            root.message = "Authentication unavailable";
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
            if (pam.message === "")
                return;
            root.messageColor = pam.messageIsError ? Theme.danger : Theme.info;
            root.message = pam.message;
        }

        onCompleted: result => {
            root.busy = false;
            root.pending = "";

            if (result === PamResult.Success) {
                root.message = "";
                root.unlocking = true;
                revealDesktop.start();
                return;
            }

            root.messageColor = Theme.danger;
            root.message = result === PamResult.MaxTries ? "Too many attempts" : "Authentication failed";
            root.rejected();
        }

        onError: {
            root.busy = false;
            root.pending = "";
            root.messageColor = Theme.danger;
            root.message = "Authentication error";
            root.rejected();
        }
    }

    WlSessionLock {
        id: session

        WlSessionLockSurface {
            id: surface

            color: Theme.bgDeep

            readonly property string desktopWallpaper: root.wallpaperFor(screen ? screen.name : "")
            readonly property bool cameraEnabled: root.hasCameraPreset(desktopWallpaper)
            readonly property bool fallbackScene: root.wallpapersResolved && (!cameraEnabled || camera.failed)

            WallpaperCamera {
                id: camera

                anchors.fill: parent
                source: surface.cameraEnabled ? root.fileUrl(surface.desktopWallpaper) : ""
                closeZoom: surface.cameraEnabled ? root.cameraPreset.zoom : 1
                focalPoint: surface.cameraEnabled
                    ? Qt.point(root.cameraPreset.x, root.cameraPreset.y) : Qt.point(0.5, 0.5)
                progress: root.pullback
            }

            BlackHole {
                id: scene

                anchors.fill: parent
                visible: surface.fallbackScene
                video: visible ? root.assets + "scenes/blackhole-panorama.mp4" : ""
                still: root.assets + "scenes/blackhole-panorama.jpg"
                orbitModels: root.assets + "clouds/"
                orbitFallback: root.assets + "greeter.png"
            }

            Loader {
                x: camera.closeupRect.x
                y: camera.closeupRect.y
                width: camera.closeupRect.width
                height: camera.closeupRect.height
                active: camera.ready && (!root.unlocking || opacity > 0)
                    && root.panoramaSource === root.basename(surface.desktopWallpaper)
                source: "../backdrop/VideoLoop.qml"
                onLoaded: item.source = root.assets + "scenes/blackhole-panorama.mp4"
                opacity: root.unlocking ? 0 : 1

                Behavior on opacity {
                    NumberAnimation { duration: 250 }
                }
            }

            Image {
                anchors.fill: parent
                source: camera.ready ? "" : root.fileUrl(surface.desktopWallpaper)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: status === Image.Ready ? root.pullback : 0
            }

            Rectangle {
                id: reproach

                anchors.fill: parent
                color: Theme.danger
                opacity: 0
            }

            SequentialAnimation {
                id: refusal

                ParallelAnimation {
                    SequentialAnimation {
                        NumberAnimation { target: shake; property: "x"; to: -14; duration: 40 }
                        NumberAnimation { target: shake; property: "x"; to: 14; duration: 60 }
                        NumberAnimation { target: shake; property: "x"; to: -8; duration: 50 }
                        NumberAnimation { target: shake; property: "x"; to: 0; duration: 60 }
                    }
                    SequentialAnimation {
                        NumberAnimation { target: reproach; property: "opacity"; to: 0.12; duration: 60 }
                        NumberAnimation { target: reproach; property: "opacity"; to: 0; duration: 320; easing.type: Easing.OutCubic }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.unlocking ? -Theme.space(2) : 0
                opacity: root.unlocking ? 0 : 1

                Behavior on anchors.verticalCenterOffset {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }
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
                    transform: Translate { id: shake }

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
                            busy: root.busy || root.unlocking
                            onAccepted: value => root.authenticate(value)
                            onPasswordChanged: scene.ping()

                            Component.onCompleted: focusInput()
                        }

                        // Reserved whether or not there is anything to say, so
                        // the plate does not resize under a failed attempt.
                        Text {
                            width: parent.width
                            height: Theme.space(4)
                            text: root.message
                            color: root.messageColor
                            elide: Text.ElideRight
                            font: Theme.bodySmall
                        }
                    }
                }
            }

            Connections {
                target: root

                function onRejected() {
                    refusal.restart();
                    well.failed = true;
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
