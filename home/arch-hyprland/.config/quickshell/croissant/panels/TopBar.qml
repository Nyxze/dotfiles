pragma ComponentBehavior: Bound

import ".."
import "../components"
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// The top strip, one per screen: three corner-cut plates over the wallpaper.
// Workspaces at the left, the focused window in the middle, the status icons,
// tray and clock at the right. The Mint desktop draws the same three plates
// from home/mint-xfce/.local/scripts/i3-workspace-buttons; keep the metrics
// (strip height, cut, cell width, colours) in step with that script.
Scope {
    id: root

    readonly property int stripHeight: Theme.space(8)
    readonly property int cut: 10
    // The plates stop at the screen edges and keep their border there.
    readonly property int bleed: 0
    readonly property int cell: 52
    readonly property int pad: 8
    readonly property color ground: Qt.rgba(Theme.bgPanel.r, Theme.bgPanel.g, Theme.bgPanel.b, 0.88)

    function control(...args) {
        Quickshell.execDetached(["qs", "-c", "croissant", "ipc", "call", ...args]);
    }

    // A cold start can leave workspaces and window classes unread, depending on
    // whether Hyprland answered before the bars were built: ask again for a few
    // seconds, until the model has settled.
    Timer {
        property int ticks: 0

        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
            if (++ticks >= 8)
                running = false;
        }
    }

    // The window each workspace last held in focus, by workspace name. Hyprland
    // only reports it when asked, so the strip keeps its own record as focus moves.
    property var lastFocused: ({})

    function noteFocus() {
        const top = Hyprland.activeToplevel;
        if (!top || !top.workspace)
            return;
        const next = Object.assign({}, root.lastFocused);
        next[top.workspace.name] = String(top.address).replace(/^0x/, "");
        root.lastFocused = next;
    }

    Connections {
        target: Hyprland

        function onActiveToplevelChanged() {
            root.noteFocus();
        }
    }

    Component.onCompleted: noteFocus()

    // heuristicLookup is a plain call: nothing tells a binding when the
    // desktop entries finish loading, so read their list to depend on it.
    function entryFor(klass) {
        if (klass === "" || DesktopEntries.applications.values.length === 0)
            return null;
        return DesktopEntries.heuristicLookup(klass);
    }

    function windowClass(top) {
        if (!top)
            return "";
        const ipc = top.lastIpcObject ? top.lastIpcObject["class"] : "";
        return ipc || (top.wayland ? top.wayland.appId : "") || "";
    }

    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: bar

            required property var modelData

            readonly property var monitor: Hyprland.monitorFor(modelData)
            readonly property var activeSpace: monitor ? monitor.activeWorkspace : null

            // The workspaces that live on this screen: numbers first, in
            // order, then named ones such as Laptop.
            readonly property var spaces: Hyprland.workspaces.values
                .filter(space => space.monitor && space.monitor.name === bar.modelData.name && !space.name.startsWith("special"))
                .sort((a, b) => {
                    const na = parseInt(a.name), nb = parseInt(b.name);
                    if (isNaN(na) !== isNaN(nb))
                        return isNaN(na) ? 1 : -1;
                    return isNaN(na) ? a.name.localeCompare(b.name) : na - nb;
                })

            // Only the screen that holds the focused window titles it.
            readonly property var focused: {
                const top = Hyprland.activeToplevel;
                return top && top.workspace && top.workspace.monitor
                    && top.workspace.monitor.name === bar.modelData.name
                    && bar.activeSpace !== null
                    && top.workspace.name === bar.activeSpace.name ? top : null;
            }
            readonly property string focusedClass: root.windowClass(focused)
            readonly property var focusedEntry: root.entryFor(focusedClass)
            readonly property string focusedIcon: focusedEntry && focusedEntry.icon
                ? Quickshell.iconPath(focusedEntry.icon, true) : ""

            screen: modelData
            color: "transparent"
            implicitHeight: root.stripHeight
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: root.stripHeight

            anchors {
                top: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "croissant-bar"

            // Workspaces.
            ChamferedRect {
                x: -root.bleed
                width: root.bleed + root.pad * 2 + cells.implicitWidth + root.cut
                height: parent.height
                chamfer: root.cut
                bottomRight: true
                color: root.ground
                borderColor: Theme.line
                borderWidth: Theme.border

                RowLayout {
                    id: cells

                    x: root.bleed + root.pad
                    height: parent.height
                    spacing: 0

                    Repeater {
                        model: bar.spaces

                        delegate: Item {
                            id: cellItem

                            required property var modelData

                            readonly property bool active: bar.activeSpace !== null
                                && bar.activeSpace.name === modelData.name
                            readonly property bool urgent: modelData.urgent && !active
                            readonly property bool occupied: modelData.toplevels
                                && modelData.toplevels.values.length > 0
                            readonly property bool hovered: touch.containsMouse

                            // The window the workspace last focused, else its first.
                            readonly property var lead: {
                                const windows = modelData.toplevels ? modelData.toplevels.values : [];
                                if (windows.length === 0)
                                    return null;
                                const last = root.lastFocused[modelData.name]
                                    || (modelData.lastIpcObject ? String(modelData.lastIpcObject.lastwindow || "") : "");
                                const bare = text => String(text).replace(/^0x/, "");
                                return windows.find(top => bare(top.address) === bare(last)) || windows[0];
                            }
                            readonly property string leadClass: root.windowClass(lead)
                            readonly property var leadEntry: root.entryFor(leadClass)
                            readonly property string leadIcon: leadEntry && leadEntry.icon
                                ? Quickshell.iconPath(leadEntry.icon, true) : ""

                            Layout.preferredWidth: Math.max(root.cell, name.implicitWidth + 20 + (leadImage.visible ? 22 : 0))
                            Layout.fillHeight: true

                            Rectangle {
                                anchors.fill: parent
                                anchors.topMargin: 1
                                visible: cellItem.hovered && !cellItem.active
                                color: Theme.bgRaised
                            }

                            // A soft glow under the rule: the one place the
                            // accent gets to spread.
                            Rectangle {
                                anchors.fill: parent
                                anchors.topMargin: 1
                                visible: cellItem.active
                                gradient: Gradient {
                                    GradientStop { position: 0; color: Qt.rgba(1, 0.831, 0, 0.26) }
                                    GradientStop { position: 1; color: Qt.rgba(1, 0.831, 0, 0) }
                                }
                            }

                            Rectangle {
                                visible: cellItem.active || cellItem.urgent
                                x: 6
                                y: 1
                                width: parent.width - 12
                                height: 3
                                color: cellItem.urgent ? Theme.danger : Theme.accent
                            }

                            Text {
                                id: name

                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: 1
                                x: (parent.width - (width + (leadImage.visible ? 22 : 0))) / 2
                                text: cellItem.modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: cellItem.active ? Font.DemiBold : Font.Normal
                                color: cellItem.active ? Theme.accent
                                    : cellItem.urgent ? Theme.danger
                                    : cellItem.hovered ? Theme.textPrimary : Theme.textMuted
                            }

                            Image {
                                id: leadImage

                                visible: cellItem.leadIcon !== ""
                                x: name.x + name.width + 6
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: 1
                                width: 16
                                height: 16
                                source: cellItem.leadIcon
                                sourceSize.width: 32
                                sourceSize.height: 32
                                fillMode: Image.PreserveAspectFit
                                opacity: cellItem.active ? 1 : 0.75
                            }

                            Rectangle {
                                visible: cellItem.occupied && !leadImage.visible
                                x: parent.width / 2 - 2
                                y: parent.height - 7
                                width: 4
                                height: 2
                                color: cellItem.active ? Theme.accent : Theme.textSecondary
                                opacity: cellItem.active ? 1 : 0.7
                            }

                            MouseArea {
                                id: touch

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Quickshell.execDetached([
                                    Quickshell.env("HOME") + "/.config/hypr/scripts/workspace-cycle.sh",
                                    cellItem.modelData.name
                                ])
                            }
                        }
                    }
                }
            }

            // The focused window.
            ChamferedRect {
                id: focusPlate

                visible: bar.focused !== null
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width * 0.4,
                    root.cut * 2 + 12 + (icon.visible ? 24 : 0) + title.implicitWidth)
                height: parent.height
                chamfer: root.cut
                bottomLeft: true
                bottomRight: true
                color: root.ground
                borderColor: Theme.line
                borderWidth: Theme.border

                Image {
                    id: icon

                    visible: bar.focusedIcon !== ""
                    x: root.cut + 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: bar.focusedIcon
                    sourceSize.width: 32
                    sourceSize.height: 32
                    fillMode: Image.PreserveAspectFit
                }

                Text {
                    id: title

                    x: root.cut + 6 + (icon.visible ? 24 : 0)
                    width: parent.width - x - root.cut - 6
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 1
                    text: bar.focused ? bar.focused.title : ""
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.textSecondary
                }
            }

            // Status, tray and clock.
            ChamferedRect {
                id: status

                x: parent.width - width + root.bleed
                width: root.cut + root.pad * 2 + tools.implicitWidth + root.bleed
                height: parent.height
                chamfer: root.cut
                bottomLeft: true
                color: root.ground
                borderColor: Theme.line
                borderWidth: Theme.border

                RowLayout {
                    id: tools

                    x: root.cut + 8
                    height: parent.height
                    spacing: Theme.space(3)

                    Repeater {
                        model: SystemTray.items

                        delegate: Item {
                            id: trayItem

                            required property var modelData

                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            Layout.alignment: Qt.AlignVCenter

                            Image {
                                anchors.fill: parent
                                source: trayItem.modelData.icon
                                sourceSize.width: 36
                                sourceSize.height: 36
                                fillMode: Image.PreserveAspectFit
                            }

                            TrayMenu {
                                id: trayMenu

                                handle: trayItem.modelData.menu
                                parentWindow: bar
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    const item = trayItem.modelData;
                                    const below = trayItem.mapToItem(null, 0, trayItem.height);
                                    if (mouse.button === Qt.MiddleButton)
                                        item.secondaryActivate();
                                    else if ((mouse.button === Qt.RightButton || item.onlyMenu) && item.hasMenu)
                                        trayMenu.openAt(below.x, below.y);
                                    else
                                        item.activate();
                                }
                            }
                        }
                    }

                    component Glyph: Item {
                        id: glyph

                        property string text: ""
                        property color color: Theme.textSecondary
                        property var action: null
                        property bool visibleGlyph: true

                        visible: visibleGlyph
                        Layout.preferredWidth: visibleGlyph ? 26 : 0
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            text: glyph.text
                            font: Theme.glyphMedium
                            color: area.containsMouse ? Theme.textPrimary : glyph.color
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (glyph.action) glyph.action()
                        }
                    }

                    Glyph {
                        text: AudioService.source ? AudioService.sourceGlyph(AudioService.source) : "󰍭"
                        color: AudioService.source && AudioService.mutedOf(AudioService.source)
                            ? Theme.danger : Theme.textSecondary
                        action: () => root.control("sidebar", "page", "input")
                    }

                    Glyph {
                        readonly property var battery: UPower.displayDevice
                        readonly property real level: battery ? battery.percentage * 100 : 0
                        readonly property bool charging: battery
                            && (battery.state === UPowerDeviceState.Charging
                                || battery.state === UPowerDeviceState.FullyCharged)

                        visibleGlyph: battery !== null && battery.isPresent
                        text: charging ? "󰂄" : ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"][Math.min(10, Math.round(level / 10))]
                        color: !charging && level <= 15 ? Theme.danger : charging ? Theme.success : Theme.textSecondary
                        action: () => root.control("sidebar", "toggle")
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: -3

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Qt.formatTime(clock.date, "HH:mm")
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: Theme.accentSoft
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Qt.formatDate(clock.date, "yyyy-MM-dd")
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }
    }
}
