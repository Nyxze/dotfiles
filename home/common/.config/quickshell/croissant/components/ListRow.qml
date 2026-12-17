import ".."
import QtQuick

// One selectable entry in a detail page: a device, a session action, a paired
// headset. The chosen one takes the banner — hatched accent body, long
// diagonal, stepped bands — and the cursor answers on the border of a plain
// plate, inverting once it lands on the chosen row.
//
// A row whose activation undoes something (disconnect) sets `confirm`: the
// first press only arms it, the readout turns into `confirmLabel` and the
// border into danger, and only a second press inside three seconds acts. The
// action target (forget) does the same unless `actionConfirm` is cleared.
Item {
    id: item

    property string glyph: ""
    property url previewSource: ""
    property string label: ""
    property string trailing: ""
    property bool selected: false
    property color accent: Theme.accent
    // Optional destructive shortcut on the right — forget a network, unpair a
    // device. Empty means the row has no second action.
    property string actionGlyph: ""
    property bool confirm: false
    property string confirmLabel: ""
    property bool actionConfirm: true
    // False for a row that only reports something: no cursor, no pointer.
    property bool interactive: true

    property bool armed: false
    property bool actionArmed: false

    readonly property bool navigable: interactive
    readonly property bool hasCursor: Cursor.item === item
    readonly property bool hasAction: actionGlyph !== ""
    // An armed row drops the banner: danger text on the accent fill is
    // unreadable, and the change of plate is itself the warning.
    readonly property bool filled: selected && !armed
    readonly property color foreground: {
        if (filled)
            return Theme.onAccent;

        return hasCursor ? Theme.textPrimary : Theme.textSecondary;
    }

    signal activated()
    signal actionActivated()

    function trigger() {
        actionArmed = false;
        if (!confirm || armed) {
            disarm();
            item.activated();
            return;
        }
        armed = true;
        armTimer.restart();
    }

    function triggerAction() {
        if (!hasAction)
            return;
        armed = false;
        if (!actionConfirm || actionArmed) {
            disarm();
            item.actionActivated();
            return;
        }
        actionArmed = true;
        armTimer.restart();
    }

    function disarm() {
        armed = false;
        actionArmed = false;
        armTimer.stop();
    }

    function navActivate() {
        trigger();
    }

    function navRemove() {
        triggerAction();
    }

    implicitHeight: 36

    onHasCursorChanged: if (!hasCursor) disarm()
    onConfirmChanged: armed = false
    onActionGlyphChanged: actionArmed = false
    onInteractiveChanged: if (!interactive) disarm()

    Timer {
        id: armTimer

        interval: 3000
        onTriggered: item.disarm()
    }

    Connections {
        target: Cursor

        function onKeyed(kind) {
            if (kind !== "activate")
                item.armed = false;
            if (kind !== "remove")
                item.actionArmed = false;
        }
    }

    // The banner fades in rather than switching on, so choosing a row reads
    // as a change of state. It leaves the scene graph once fully faded out.
    BannerPlate {
        id: banner

        anchors.fill: parent
        opacity: item.filled ? 1 : 0
        visible: opacity > 0
        color: item.accent

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durHover
            }
        }
    }

    // The cursor's plate: a breath of accent under the pointer, deeper while
    // it is held, over the border that marks the stop. Only the colour is
    // eased; the border is a state, not a transition.
    ChamferedRect {
        anchors.fill: parent
        visible: !item.filled
        bottomRight: true
        chamfer: 4
        color: Qt.alpha(item.armed || item.actionArmed ? Theme.danger : Theme.accent,
            mouse.pressed ? 0.16 : (item.hasCursor || item.armed || item.actionArmed ? 0.06 : 0))
        borderWidth: item.hasCursor || item.armed || item.actionArmed ? Theme.borderEmphasis : 0
        borderColor: item.armed || item.actionArmed ? Theme.danger : Theme.accent

        Behavior on color {
            ColorAnimation {
                duration: Theme.durHover
            }
        }
    }

    Item {
        id: leading

        anchors.left: parent.left
        anchors.leftMargin: Theme.space(3)
        anchors.verticalCenter: parent.verticalCenter
        width: imagePreview.visible ? Theme.space(7) : icon.implicitWidth
        height: Theme.space(7)

        Image {
            id: imagePreview

            anchors.fill: parent
            visible: status === Image.Ready
            source: item.previewSource
            sourceSize.width: 72
            sourceSize.height: 72
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
        }

        Text {
            id: icon

            anchors.centerIn: parent
            visible: item.glyph !== "" && !imagePreview.visible
            text: item.glyph
            color: item.foreground
            font: Theme.glyphSmall

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durHover
                }
            }
        }

    }

    Text {
        anchors.left: leading.visible ? leading.right : parent.left
        anchors.leftMargin: Theme.space(3)
        anchors.right: trail.left
        anchors.rightMargin: Theme.space(2)
        anchors.verticalCenter: parent.verticalCenter
        text: item.label
        elide: Text.ElideRight
        color: item.foreground
        font: Theme.body

        Behavior on color {
            ColorAnimation {
                duration: Theme.durHover
            }
        }
    }

    Text {
        id: trail

        // The action slot is reserved whether or not the target shows, so the
        // readout never sits under the forget button that hover reveals.
        anchors.right: item.hasAction ? actionSlot.left : parent.right
        // Clear the tail, or the readout ends up under the bands.
        anchors.rightMargin: (item.filled && !item.hasAction ? banner.clearance : 0) + (item.hasAction ? Theme.space(1) : Theme.space(3))
        anchors.verticalCenter: parent.verticalCenter
        text: item.armed ? (item.confirmLabel || "Confirm?") : item.trailing
        color: {
            if (item.armed)
                return Theme.danger;
            return item.filled ? Qt.alpha(Theme.onAccent, 0.72) : Theme.textMuted;
        }
        font: Theme.bodySmall
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        enabled: item.interactive
        hoverEnabled: item.interactive
        cursorShape: item.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onContainsMouseChanged: {
            if (containsMouse)
                Cursor.claim(item);
        }
        onClicked: item.trigger()
    }

    // Stacked after the row's own MouseArea so it wins the click.
    Item {
        id: actionSlot

        anchors.right: parent.right
        anchors.rightMargin: (item.filled ? banner.clearance : 0) + Theme.space(1)
        anchors.verticalCenter: parent.verticalCenter
        width: item.hasAction ? Theme.space(7) : 0
        height: Theme.space(7)

        // Only on the row that has the cursor: a target that appears under a
        // pointer merely passing by is how a saved network got forgotten.
        Rectangle {
            anchors.fill: parent
            visible: item.hasAction && item.hasCursor && item.interactive
            color: item.actionArmed || actionMouse.containsMouse ? Theme.danger : "transparent"

            Text {
                anchors.centerIn: parent
                // The check asks for the second press that forgets.
                text: item.actionArmed ? "󰄬" : item.actionGlyph
                color: item.filled && !actionMouse.containsMouse && !item.actionArmed ? Theme.onAccent : Theme.textPrimary
                font: Theme.glyphSmall
            }

            MouseArea {
                id: actionMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: item.triggerAction()
            }

        }

    }

}
