import ".."
import Quickshell
import Quickshell.Wayland
import QtQuick

// Shared chrome for every popup panel: layer-shell placement, the cut frame,
// Escape to close, and opening on whichever screen has focus.
// Children are placed inside the padded frame.
PanelWindow {
    id: panel

    default property alias content: body.data

    // Shows up in `hyprctl layers`; give each panel its own so window rules and
    // debugging can tell them apart.
    property string surfaceName: "croissant-panel"

    property bool shown: false
    property var resolvedScreen: null

    // 0..1, eased toward `shown`. The surface stays mapped while it eases out
    // and unmaps the moment it settles, so a closed panel owns no animation,
    // no timer and no window. Input is never held: `shown` flips at once and
    // everything keyed to it (focus, polling) stands down immediately.
    property real presence: shown ? 1 : 0
    // Emitted once the exit has finished and the surface is unmapped.
    signal hidden

    // The item that should hold Qt's active focus once the surface is up.
    // Layer-shell hands the surface keyboard focus, but Qt still needs a
    // target inside it or no Keys handler ever fires.
    property Item focusTarget: frame

    // Height of the visible frame, or -1 to fill the window. A panel anchored
    // top to bottom gets the real available height from the compositor, which
    // is the only way to know what the bar's exclusive zone left over; the
    // input mask then keeps the unused strip click-through.
    property int contentHeight: -1
    property int panelWidth: 380
    property int panelHeight: 0
    readonly property int topReserved: 0

    implicitWidth: panelWidth
    implicitHeight: panelHeight

    property bool panelTop: false
    property bool panelRight: false
    property bool panelBottom: false
    property bool panelLeft: false
    property int panelTopMargin: 0
    property int panelRightMargin: 0
    property int panelBottomMargin: 0
    property int panelLeftMargin: 0

    anchors.top: panelTop
    anchors.right: panelRight
    anchors.bottom: panelBottom
    anchors.left: panelLeft
    margins.top: panelTopMargin
    margins.right: panelRightMargin
    margins.bottom: panelBottomMargin
    margins.left: panelLeftMargin

    visible: shown || presence > 0
    screen: resolvedScreen
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: surfaceName

    // Hyprland hands an OnDemand layer keyboard focus as soon as it maps, so a
    // panel summoned from a keybind is already listening. Qt still needs an
    // active-focus target inside the surface, and reopening does not restore
    // one on its own.
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Behavior on presence {
        NumberAnimation {
            duration: panel.shown ? Theme.durOpen : Theme.durClose
            easing.type: Easing.OutCubic
        }
    }

    onPresenceChanged: {
        if (presence === 0 && !shown)
            hidden();
    }

    onShownChanged: {
        if (!shown)
            return;
        Qt.callLater(function () {
            if (panel.shown && panel.focusTarget)
                panel.focusTarget.forceActiveFocus();
        });
    }

    // Sit clear of the bar without reserving any space: Normal respects other
    // surfaces' exclusive zones, and a zero zone claims none.
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0

    // Named openPanel/closePanel rather than open/close: PanelWindow inherits
    // Window, which already defines those.
    function openPanel() {
        FocusedScreen.resolve(function (screen) {
            if (screen)
                panel.resolvedScreen = screen;
            panel.shown = true;
        });
    }

    function closePanel() {
        shown = false;
    }

    function toggle() {
        if (shown)
            closePanel();
        else
            openPanel();
    }

    // Overridable: a panel with its own navigation backs out one level before
    // it closes. Not named `escape`: QML reserves it, like open/close/show/hide.
    function dismiss() {
        closePanel();
    }

    mask: Region {
        item: frame
    }

    ChamferedRect {
        id: frame

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: panel.contentHeight < 0
            ? panel.height
            : Math.min(panel.contentHeight, panel.height)

        // Opposite corners cut, like every other plate. A Shape does not clip
        // its children, so the grid below runs into the two cut corners — at
        // 1% amplitude it is under the threshold of visibility there, which is
        // the only reason this works without a masking shader.
        topLeft: true
        bottomRight: true
        color: Theme.bgPanel
        borderColor: Theme.line
        borderWidth: Theme.border

        focus: true
        Keys.onEscapePressed: panel.dismiss()

        // Short slide and fade. The layer surface itself never moves; only the
        // plate does, so the compositor sees no geometry change.
        opacity: panel.presence
        transform: Translate {
            x: (1 - panel.presence) * Theme.slide
        }

        // Grid, not hatch: a ground this large would turn the stronger
        // diagonal into a filter over the whole panel rather than a material.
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
