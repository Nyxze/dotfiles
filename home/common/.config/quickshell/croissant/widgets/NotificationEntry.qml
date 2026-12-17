import ".."
import "../components"
import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts

// One notification, rendered the same way whether it is a live toast or a row
// in the history.
ChamferedRect {
    id: entry

    required property var notification
    // Arrival time in epoch milliseconds, 0 when unknown (no stamp is drawn).
    property real received: 0
    // A live toast carries the accent rail; the feed keeps it for urgency alone.
    property bool live: false

    readonly property bool hasNotification: notification !== null
    readonly property int actionCount: hasNotification ? notification.actions.length : 0
    readonly property bool critical: hasNotification
        && notification.urgency === NotificationUrgency.Critical
    readonly property string iconSource: {
        if (!hasNotification)
            return "";
        return notification.image
            || (notification.appIcon ? Quickshell.iconPath(notification.appIcon, true) : "");
    }

    signal dismissed

    readonly property bool navigable: true
    readonly property bool hasCursor: Cursor.item === entry

    // Enter takes the notification's first action when it offers one, since
    // that is what the sender wants you to do with it; x always just clears it.
    function navActivate() {
        const action = entry.actionAt(0);
        if (!action)
            return;
        action.invoke();
        entry.dismissed();
    }

    function actionAt(index) {
        if (!entry.hasNotification || index < 0 || index >= entry.notification.actions.length)
            return null;
        return entry.notification.actions[index];
    }

    function navRemove() {
        entry.dismissed();
    }

    readonly property string stamp: received > 0 ? Qt.formatTime(new Date(received), "HH:mm") : ""

    implicitHeight: layout.implicitHeight + Theme.space(6)
    visible: hasNotification
    topLeft: true
    bottomRight: true
    color: Theme.mix(Theme.bgRaised, Theme.accent, hasCursor ? 0.05 : 0)

    Behavior on color {
        ColorAnimation {
            duration: Theme.durHover
        }
    }

    // A toast arrives rather than appears. The list the delegates come from
    // is rebuilt whole on every change, so an older toast that is merely
    // re-created must not play it again: only a fresh one does.
    Component.onCompleted: {
        if (live && received > 0 && Date.now() - received < 600)
            arrive.start();
    }

    transform: Translate {
        id: arrival
    }

    ParallelAnimation {
        id: arrive

        NumberAnimation {
            target: entry
            property: "opacity"
            from: 0
            to: 1
            duration: Theme.durOpen
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            target: arrival
            property: "x"
            from: Theme.slide
            to: 0
            duration: Theme.durOpen
            easing.type: Easing.OutCubic
        }
    }
    borderWidth: entry.hasCursor || entry.critical ? Theme.borderEmphasis : Theme.border
    borderColor: {
        if (entry.hasCursor)
            return Theme.accent;
        return critical ? Theme.danger : Theme.line;
    }

    HoverHandler {
        onHoveredChanged: if (hovered)
            Cursor.item = entry
    }

    // Urgency and arrival, in one rail at the width every other rail uses. It
    // starts below the cut corner so it never touches the chamfer.
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.chamfer
        visible: entry.critical || entry.live
        width: Theme.space(1)
        color: entry.critical ? Theme.danger : Theme.accent
    }

    RowLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.space(3)
        spacing: Theme.space(3)

        Image {
            visible: entry.iconSource !== ""
            source: entry.iconSource
            Layout.preferredWidth: Theme.space(8)
            Layout.preferredHeight: Theme.space(8)
            Layout.alignment: Qt.AlignTop
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 68
            sourceSize.height: 68
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.space(1)

            // Source and time, small and above the message, so the summary
            // is the first thing read and the metadata never competes with it.
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space(2)

                Text {
                    Layout.fillWidth: true
                    text: entry.hasNotification ? entry.notification.appName : ""
                    elide: Text.ElideRight
                    color: Theme.textMuted
                    font: Theme.micro
                }

                Text {
                    visible: entry.stamp !== ""
                    text: entry.stamp
                    color: Theme.textMuted
                    font: Theme.micro
                }
            }

            Text {
                Layout.fillWidth: true
                text: entry.hasNotification ? entry.notification.summary : ""
                color: Theme.textPrimary
                elide: Text.ElideRight
                font: Theme.h3
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: entry.hasNotification ? entry.notification.body : ""
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                maximumLineCount: 4
                elide: Text.ElideRight
                textFormat: Text.StyledText
                font: Theme.body
                lineHeight: Theme.bodyLineHeight
                lineHeightMode: Text.FixedHeight
            }

            Flow {
                Layout.fillWidth: true
                Layout.topMargin: Theme.space(1)
                visible: entry.actionCount > 0
                spacing: Theme.space(2)

                Repeater {
                    model: entry.actionCount

                    Rectangle {
                        required property int index

                        readonly property var action: entry.actionAt(index)

                        // Secondary: a dark plate inside an accent hairline.
                        // The accent fill is what a primary action takes, and
                        // a notification's own buttons are never that.
                        width: actionLabel.implicitWidth + Theme.space(5)
                        height: Theme.space(7)
                        color: actionMouse.containsMouse ? Theme.accent : Theme.bgDeep
                        border.width: actionMouse.containsMouse ? 0 : Theme.border
                        border.color: Theme.accent

                        Text {
                            id: actionLabel
                            anchors.centerIn: parent
                            text: parent.action ? parent.action.text : ""
                            color: actionMouse.containsMouse ? Theme.onAccent : Theme.textSecondary
                            font: Theme.label
                        }

                        MouseArea {
                            id: actionMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!parent.action)
                                    return;
                                parent.action.invoke();
                                entry.dismissed();
                            }
                        }
                    }
                }
            }
        }

        IconButton {
            cursorTarget: entry
            Layout.alignment: Qt.AlignTop
            glyph: "×"
            onActivated: if (entry.hasNotification)
                entry.dismissed()
        }
    }
}
