import ".."
import QtQuick

// Password input shared by the greeter and lock screen.
Rectangle {
    id: field

    property string placeholder: "Password"
    property bool busy: false

    readonly property alias password: input.text

    signal accepted(string value)
    signal stepped(int delta)

    function clear() {
        input.text = "";
    }

    function focusInput() {
        input.forceActiveFocus();
    }

    implicitHeight: Theme.space(11)
    color: Theme.bgDeep
    border.width: Theme.border
    border.color: Theme.line

    TextInput {
        id: input

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Theme.space(4)
        anchors.rightMargin: Theme.space(4)
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        // The surface has exactly one thing to type into, so the field claims
        // the window's focus rather than waiting to be given it: marked here,
        // it is refocused on its own every time the window is activated.
        focus: true
        echoMode: TextInput.Password
        readOnly: field.busy
        color: Theme.textPrimary
        selectionColor: Theme.accent
        selectedTextColor: Theme.onAccent
        font: Theme.body

        onAccepted: field.accepted(text)

        Keys.onUpPressed: field.stepped(-1)
        Keys.onDownPressed: field.stepped(1)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: field.placeholder
            color: Theme.textMuted
            font: Theme.body
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        onClicked: field.focusInput()
    }
}
