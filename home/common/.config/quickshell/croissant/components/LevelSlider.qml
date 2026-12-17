import ".."
import QtQuick

// Horizontal 0..1 slider. Reports drags through `moved` rather than writing
// `value` itself, so the owner stays the single source of truth.
Item {
    id: slider

    property real value: 0
    property bool dimmed: false
    // How far one press on the trough moves the value. A press never jumps
    // to the pointer: a stray click at the far end of a volume trough must
    // not take the level from 20% to 100% in one go.
    property real step: 0.1
    signal moved(real value)

    implicitHeight: Theme.space(6)

    // The trough is a well, cut into the panel rather than laid on it; the
    // fill stops short of the border so the level reads as sitting inside it.
    Rectangle {
        id: trough
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: Theme.space(2)
        color: Theme.bgDeep
        border.width: Theme.border
        border.color: Theme.line

        Rectangle {
            x: Theme.border
            y: Theme.border
            width: Math.max(0, Math.min(1, slider.value)) * (parent.width - 2 * Theme.border)
            height: parent.height - 2 * Theme.border
            color: slider.dimmed ? Theme.line : Theme.accent

            Behavior on width {
                enabled: !mouse.pressed
                NumberAnimation {
                    duration: Theme.durPress
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // A thin index at the end of the fill, not a second object to aim at.
    Rectangle {
        id: handle

        x: Math.max(0, Math.min(1, slider.value)) * (parent.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.space(1)
        // Grows a step while held: the index you are dragging reads as taken.
        height: mouse.pressed && mouse.dragging ? Theme.space(6) : Theme.space(5)
        color: mouse.pressed ? Theme.textPrimary : (slider.dimmed ? Theme.textMuted : Theme.accentSoft)

        // Follows the value eased, except under a drag, where any lag would
        // read as the control resisting the hand.
        Behavior on x {
            enabled: !mouse.pressed
            NumberAnimation {
                duration: Theme.durPress
                easing.type: Easing.OutCubic
            }
        }

        Behavior on height {
            NumberAnimation {
                duration: Theme.durPress
                easing.type: Easing.OutCubic
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme.durHover
            }
        }
    }

    MouseArea {
        id: mouse

        // Set while the press started on the handle; only then does the
        // pointer drive the value, and from where it grabbed, not the centre.
        property bool dragging: false
        property real grab: 0

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function clamp(v) {
            return Math.max(0, Math.min(1, v));
        }

        function valueAt(x) {
            const travel = slider.width - handle.width;
            return travel > 0 ? clamp((x - handle.width / 2) / travel) : slider.value;
        }

        onPressed: mouseEvent => {
            const centre = handle.x + handle.width / 2;
            // A little slop around the handle, which is only 4px wide.
            if (Math.abs(mouseEvent.x - centre) <= handle.width / 2 + Theme.space(3)) {
                dragging = true;
                grab = mouseEvent.x - centre;
                return;
            }
            dragging = false;
            const target = valueAt(mouseEvent.x);
            const delta = Math.max(-slider.step, Math.min(slider.step, target - slider.value));
            slider.moved(clamp(slider.value + delta));
        }
        onPositionChanged: mouseEvent => {
            if (pressed && dragging)
                slider.moved(valueAt(mouseEvent.x - grab));
        }
        onReleased: dragging = false
        onCanceled: dragging = false
    }
}
