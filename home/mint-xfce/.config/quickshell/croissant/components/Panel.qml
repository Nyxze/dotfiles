import ".."
import Quickshell
import Quickshell.Io
import Quickshell.I3
import QtQuick

// A normal X11 window stays out of i3's dock area. i3 floats Croissant windows
// by title, so opening a sidebar never reserves most of the desktop.
FloatingWindow {
    id: panel

    default property alias content: body.data

    property string surfaceName: "croissant-panel"
    property bool shown: false
    property var resolvedScreen: null

    // 0..1, eased toward `shown`. i3 owns this window's geometry, so motion
    // happens to the plate inside it, never to the window. The entry waits for
    // i3 to place the window (`placed`) so the slide never plays at the
    // wrong spot, and the window unmaps the moment the exit settles. Input is
    // never held: `shown` flips at once and everything keyed to it stands down.
    property bool placed: false
    property real presence: shown && placed ? 1 : 0
    // Emitted once the exit has finished and the window is unmapped.
    signal hidden
    property Item focusTarget: frame
    property int contentHeight: -1
    property int panelWidth: 380
    property int panelHeight: 0
    readonly property int topReserved: Theme.space(8) // Native Xfce top panel.

    property bool panelTop: false
    property bool panelRight: false
    property bool panelBottom: false
    property bool panelLeft: false
    property int panelTopMargin: 0
    property int panelRightMargin: 0
    property int panelBottomMargin: 0
    property int panelLeftMargin: 0
    property int exclusionMode: 0

    readonly property var targetScreen: resolvedScreen || (Quickshell.screens.length ? Quickshell.screens[0] : null)
    readonly property int availableWidth: targetScreen ? Math.max(1, targetScreen.width - panelLeftMargin - panelRightMargin) : panelWidth
    readonly property int availableHeight: targetScreen ? Math.max(1, targetScreen.height - panelTopMargin - panelBottomMargin) : panelHeight

    title: surfaceName
    visible: shown || presence > 0
    screen: resolvedScreen
    color: "transparent"
    implicitWidth: Math.min(panelLeft && panelRight ? availableWidth : panelWidth, availableWidth)
    implicitHeight: Math.min(contentHeight >= 0 ? contentHeight : panelHeight, availableHeight)
    readonly property int desiredX: !targetScreen ? 0 : panelLeft ? targetScreen.x + panelLeftMargin
        : panelRight ? targetScreen.x + targetScreen.width - panelRightMargin - implicitWidth
        : targetScreen.x + (targetScreen.width - implicitWidth) / 2
    readonly property int desiredY: !targetScreen ? 0 : panelTop ? targetScreen.y + panelTopMargin
        : panelBottom ? targetScreen.y + targetScreen.height - panelBottomMargin - implicitHeight
        : targetScreen.y + (targetScreen.height - implicitHeight) / 2

    // i3 owns the size and position of a floating window after mapping, so the
    // geometry is pushed through i3-msg. The reply is checked and the command
    // retried, because the first attempts can land before the window is mapped.
    // `move absolute position` is needed: plain `move position` is relative to
    // the window's own output, which would apply the screen offset twice.
    property int placeAttempts: 0
    property bool placeDirty: false
    readonly property int maxPlaceAttempts: 8

    function reflow() {
        if (shown)
            positionTimer.restart();
    }

    onImplicitWidthChanged: reflow()
    onImplicitHeightChanged: reflow()
    onPanelTopMarginChanged: reflow()
    onDesiredXChanged: reflow()
    onDesiredYChanged: reflow()

    // The window can vanish without us asking: i3 closes it, or the X window
    // is destroyed. Keep `shown` equal to reality so the next toggle opens.
    onBackingWindowVisibleChanged: if (!backingWindowVisible && shown) closePanel()
    onClosed: closePanel()

    function runPlacement() {
        if (!shown)
            return;
        if (positioner.running) {
            placeDirty = true; // Queue it: the reflow that arrives mid-run is not dropped.
            return;
        }
        positioner.handled = false;
        positioner.command = ["i3-msg", "[title=\"^" + surfaceName + "$\"] resize set width "
            + Math.max(1, Math.round(implicitWidth)) + " px height " + Math.max(1, Math.round(implicitHeight))
            + " px, move absolute position " + Math.round(desiredX) + " px " + Math.round(desiredY) + " px"];
        positioner.running = true;
    }

    function placementDone(ok) {
        if (positioner.handled)
            return;
        positioner.handled = true;
        if (!shown)
            return;
        if (ok) {
            placeAttempts = 0;
            placed = true;
            if (placeDirty) {
                placeDirty = false;
                runPlacement();
            }
        } else if (placeAttempts < maxPlaceAttempts) {
            placeAttempts += 1;
            retryTimer.restart();
        } else {
            console.warn("Panel: i3 refused to place " + surfaceName);
            placeAttempts = 0;
            placed = true; // Show it where it is rather than never.
            if (placeDirty) {
                placeDirty = false;
                runPlacement();
            }
        }
    }

    onShownChanged: {
        if (!shown) {
            positionTimer.stop();
            retryTimer.stop();
            placeGuard.stop();
            placeDirty = false;
            placeAttempts = 0;
        }
    }

    // Only runs between a request to open and i3's first answer.
    Timer {
        id: placeGuard
        interval: 900
        onTriggered: panel.placed = true
    }

    Behavior on presence {
        NumberAnimation {
            duration: panel.shown ? Theme.durOpen : Theme.durClose
            easing.type: Easing.OutCubic
        }
    }

    onPresenceChanged: {
        if (presence === 0 && !shown) {
            placed = false;
            hidden();
        }
    }

    Timer {
        id: positionTimer
        interval: 100
        onTriggered: {
            panel.placeAttempts = 0;
            panel.runPlacement();
        }
    }

    Timer {
        id: retryTimer
        interval: 40
        onTriggered: panel.runPlacement()
    }

    Process {
        id: positioner
        property bool handled: false

        stdout: StdioCollector {
            onStreamFinished: {
                let ok = false;
                try {
                    const reply = JSON.parse(this.text);
                    ok = reply.length > 0 && reply.every(entry => entry.success === true);
                } catch (error) {
                    ok = false;
                }
                panel.placementDone(ok);
            }
        }

        onExited: exitCode => {
            if (exitCode !== 0)
                panel.placementDone(false);
        }
    }

    // i3 events the window itself cannot report: the container closing, or the
    // workspace changing underneath a panel that stays mapped but hidden.
    Connections {
        target: I3

        function onRawEvent(event) {
            if (!panel.shown)
                return;
            if (event.type === "workspace") {
                try {
                    // Only a switch on one output hides the panel's workspace;
                    // focus merely crossing to another output leaves it alone.
                    const data = JSON.parse(event.data);
                    if (data.change === "focus" && data.current && data.old && data.current.output === data.old.output)
                        panel.closePanel();
                } catch (error) {}
            } else if (event.type === "window") {
                try {
                    const data = JSON.parse(event.data);
                    if (data.change === "close" && data.container && data.container.name === panel.surfaceName)
                        panel.closePanel();
                } catch (error) {}
            }
        }
    }

    function openPanel() {
        FocusedScreen.resolve(function (screen) {
            if (screen)
                panel.resolvedScreen = screen;
            panel.placed = false;
            panel.shown = true;
            positionTimer.restart();
            placeGuard.restart();
            Qt.callLater(function () {
                if (panel.shown && panel.focusTarget)
                    panel.focusTarget.forceActiveFocus();
            });
        });
    }

    function closePanel() { shown = false; }
    function toggle() { shown ? closePanel() : openPanel(); }
    function dismiss() { closePanel(); }

    ChamferedRect {
        id: frame
        anchors.fill: parent
        topLeft: true
        bottomRight: true
        color: Theme.bgPanel
        borderColor: Theme.line
        borderWidth: Theme.border
        focus: true
        Keys.onEscapePressed: panel.dismiss()

        // Short slide and fade of the plate inside the window; the X window
        // itself never animates.
        opacity: panel.presence
        transform: Translate {
            x: (1 - panel.presence) * Theme.slide
        }

        Texture {
            anchors.fill: parent
            kind: "grid"
        }

        Item {
            id: body
            anchors.fill: parent
            anchors.margins: Theme.padding
        }
    }
}
