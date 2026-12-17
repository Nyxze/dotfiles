import ".."
import "../widgets"
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Live notifications, stacked under the bar. Not built on Panel: toasts carry
// no frame of their own and must never take keyboard focus.
PanelWindow {
    id: toasts

    // Shifted aside while the sidebar is open so the two do not stack up.
    property int sideOffset: 0

    visible: NotificationService.popupIds.length > 0

    anchors {
        top: true
        right: true
    }

    margins {
        top: 10
        right: 10 + sideOffset
    }

    implicitWidth: 380
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "croissant-toasts"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0

    ColumnLayout {
        id: stack

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Theme.space(2)

        Repeater {
            model: NotificationService.popupIds

            NotificationEntry {
                id: toast

                required property int modelData

                notification: NotificationService.notificationFor(modelData)
                received: NotificationService.timeFor(modelData)
                live: true
                Layout.fillWidth: true

                onDismissed: NotificationService.dismiss(modelData)

                // A zero or negative expireTimeout means "until dismissed";
                // critical notifications are held regardless.
                readonly property int dwell: {
                    if (!notification)
                        return 0;
                    if (notification.urgency === NotificationUrgency.Critical)
                        return 0;
                    if (notification.expireTimeout > 0)
                        return notification.expireTimeout;
                    return notification.urgency === NotificationUrgency.Low ? 4000 : 7000;
                }

                Timer {
                    interval: toast.dwell
                    running: toast.dwell > 0 && !hover.hovered
                    onTriggered: NotificationService.dropPopup(toast.modelData)
                }

                HoverHandler {
                    id: hover
                }
            }
        }
    }
}
