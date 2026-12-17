import ".."
import "../components"
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// The context menu of a tray application, drawn as a Croissant plate instead
// of by Qt, so it follows the palette of the shell and not the one of qt6ct.
// Submenus replace the list in place; the first row steps back out. It lives in
// a transparent overlay that covers the screen, which is what lets a click
// anywhere else, or Escape, close it.
PanelWindow {
    id: popup

    // The QsMenuHandle the application publishes.
    property var handle: null
    property var parentWindow: null
    property real anchorX: 0
    property real anchorY: 0
    visible: false
    screen: parentWindow ? parentWindow.screen : null
    // Opened submenus, outermost first.
    property var trail: []
    readonly property var current: trail.length > 0 ? trail[trail.length - 1] : handle

    readonly property int rowHeight: Theme.space(7)

    function openAt(x, y) {
        trail = [];
        anchorX = x;
        anchorY = y;
        visible = true;
        keys.forceActiveFocus();
    }

    function clean(text) {
        return String(text || "").replace(/&(.)/g, "$1");
    }

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "croissant-traymenu"

    FocusScope {
        id: keys

        anchors.fill: parent
        Keys.onEscapePressed: popup.visible = false

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: popup.visible = false
        }
    }

    QsMenuOpener {
        id: opener

        menu: popup.current
    }

    ChamferedRect {
        id: plate

        // Hangs from the icon, its right edge under it, kept on the screen.
        width: Math.max(220, Math.ceil(column.implicitWidth) + Theme.space(4))
        height: column.implicitHeight + Theme.space(4)
        x: Math.max(Theme.space(2), Math.min(popup.anchorX + 22 - width, popup.width - width - Theme.space(2)))
        y: popup.anchorY + 2
        chamfer: 10
        bottomLeft: true
        color: Theme.bgPanel
        borderColor: Theme.line
        borderWidth: Theme.border
    }

    MouseArea {
        // Swallows clicks on the plate so they do not reach the catcher below.
        x: plate.x
        y: plate.y
        width: plate.width
        height: plate.height
    }

    ColumnLayout {
        id: column

        x: plate.x + Theme.space(2)
        y: plate.y + Theme.space(2)
        width: plate.width - Theme.space(4)
        spacing: 0

        Loader {
            Layout.fillWidth: true
            active: popup.trail.length > 0
            visible: active

            sourceComponent: Item {
                implicitHeight: popup.rowHeight
                implicitWidth: backText.implicitWidth + Theme.space(8)

                Rectangle {
                    anchors.fill: parent
                    visible: backArea.containsMouse
                    color: Theme.bgRaised
                }

                Text {
                    id: backText

                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.space(2)
                    text: "‹  Back"
                    font: Theme.body
                    color: Theme.textSecondary
                }

                MouseArea {
                    id: backArea

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: popup.trail = popup.trail.slice(0, -1)
                }
            }
        }

        Repeater {
            model: opener.children

            delegate: Item {
                id: row

                required property var modelData

                readonly property bool separator: modelData.isSeparator
                readonly property bool checked: modelData.buttonType !== QsMenuButtonType.None
                    && modelData.checkState === Qt.Checked

                Layout.fillWidth: true
                implicitHeight: separator ? Theme.space(2) : popup.rowHeight
                implicitWidth: separator ? 0 : label.implicitWidth + Theme.space(14)
                    + (modelData.icon !== "" ? Theme.space(6) : 0)

                Rectangle {
                    visible: row.separator
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Theme.space(2)
                    anchors.rightMargin: Theme.space(2)
                    height: 1
                    color: Theme.line
                }

                Rectangle {
                    anchors.fill: parent
                    visible: !row.separator && row.modelData.enabled && area.containsMouse
                    color: Theme.bgRaised
                }

                Rectangle {
                    visible: !row.separator && row.modelData.enabled && area.containsMouse
                    width: 2
                    height: parent.height
                    color: Theme.accent
                }

                Text {
                    visible: !row.separator
                    x: Theme.space(2)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.space(4)
                    text: row.checked ? "󰄬" : ""
                    font: Theme.glyphSmall
                    color: Theme.accent
                }

                Image {
                    visible: !row.separator && row.modelData.icon !== ""
                    x: Theme.space(7)
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: row.modelData.icon
                    sourceSize.width: 32
                    sourceSize.height: 32
                    fillMode: Image.PreserveAspectFit
                }

                Text {
                    id: label

                    visible: !row.separator
                    x: Theme.space(7) + (row.modelData.icon !== "" ? Theme.space(6) : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    text: popup.clean(row.modelData.text)
                    font: Theme.body
                    color: row.modelData.enabled ? Theme.textPrimary : Theme.textMuted
                }

                Text {
                    visible: !row.separator && row.modelData.hasChildren
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.space(3)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "›"
                    font: Theme.body
                    color: Theme.textSecondary
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    enabled: !row.separator && row.modelData.enabled
                    hoverEnabled: true
                    onClicked: {
                        if (row.modelData.hasChildren) {
                            popup.trail = popup.trail.concat([row.modelData]);
                        } else {
                            row.modelData.triggered();
                            popup.visible = false;
                        }
                    }
                }
            }
        }
    }
}
