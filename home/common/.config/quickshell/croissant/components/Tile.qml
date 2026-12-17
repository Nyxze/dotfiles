import ".."
import QtQuick

// Quick-settings tile. Clicking the body toggles the thing it stands for; an
// expandable tile also carries a chevron that opens its detail page instead.
//
// A tile is a toggle, not a choice among several, so its on state takes the
// accent rail rather than the fill — four tiles all filled would be most of a
// panel gone yellow. The cursor answers on the border.
ChamferedRect {
    id: tile

    property string glyph: ""
    property string label: ""
    property string sublabel: ""
    // Up to two short lines of live detail, top right beside the glyph.
    property string caption: ""
    property bool active: false
    property bool expandable: false
    property bool available: true
    // A tile waiting on a second press says so in its sublabel.
    property color sublabelColor: Theme.textMuted

    signal toggled
    signal expanded

    readonly property bool navigable: available
    readonly property bool hasCursor: Cursor.item === tile
    readonly property bool pressed: body.pressed && available

    function navActivate() {
        if (available)
            tile.toggled();
    }

    readonly property color foreground: active ? Theme.textPrimary : Theme.textSecondary

    implicitHeight: 64
    // Opposite corners cut, not all four: a plate reads as machined rather than
    // as an octagon.
    topLeft: true
    bottomRight: true
    // A breath of accent under the cursor and a deeper one under the finger:
    // the same colour at two strengths, not a new fill.
    color: Theme.mix(Theme.bgRaised, Theme.accent, pressed ? 0.14 : (hasCursor ? 0.05 : 0))
    borderColor: hasCursor ? Theme.accent : Theme.line
    borderWidth: hasCursor ? Theme.borderEmphasis : Theme.border
    opacity: available ? 1 : 0.42
    scale: pressed ? 0.985 : 1

    Behavior on color {
        ColorAnimation {
            duration: Theme.durHover
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: Theme.durPress
            easing.type: Easing.OutCubic
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.durHover
        }
    }

    // The standing state, at the width the dock marks its active item with.
    // It grows in from nothing rather than appearing, so a toggle reads as
    // something that happened.
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.chamfer
        width: tile.active ? Theme.space(1) : 0
        color: Theme.accent

        Behavior on width {
            NumberAnimation {
                duration: Theme.durHover
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        id: body
        anchors.fill: parent
        enabled: tile.available
        hoverEnabled: true
        cursorShape: tile.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onContainsMouseChanged: if (containsMouse) Cursor.claim(tile)
        onClicked: tile.toggled()
    }

    Text {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: Theme.space(3)
        anchors.topMargin: Theme.space(2)
        text: tile.glyph
        color: tile.active ? Theme.accent : Theme.textMuted
        font: Theme.glyphMedium

        Behavior on color {
            ColorAnimation {
                duration: Theme.durHover
            }
        }
    }

    Text {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: sub.top
        anchors.leftMargin: Theme.space(3)
        anchors.rightMargin: Theme.space(3)
        text: tile.label
        elide: Text.ElideRight
        color: tile.foreground
        font: Theme.label

        Behavior on color {
            ColorAnimation {
                duration: Theme.durHover
            }
        }
    }

    Text {
        id: sub
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Theme.space(3)
        anchors.rightMargin: Theme.space(3)
        anchors.bottomMargin: Theme.space(2)
        text: tile.sublabel
        elide: Text.ElideRight
        color: tile.sublabelColor
        font: Theme.bodySmall
    }

    Text {
        anchors.right: tile.expandable ? chevronBox.left : parent.right
        anchors.top: parent.top
        anchors.rightMargin: tile.expandable ? Theme.space(1) : Theme.space(3)
        anchors.topMargin: Theme.space(2)
        horizontalAlignment: Text.AlignRight
        text: tile.caption
        visible: tile.caption !== ""
        color: Theme.textMuted
        font: Theme.shortcut
    }

    Rectangle {
        id: chevronBox
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: Theme.space(1)
        anchors.topMargin: Theme.space(1)
        visible: tile.expandable
        width: Theme.space(6)
        height: Theme.space(6)
        color: chevron.containsMouse ? Qt.alpha(tile.foreground, 0.2) : "transparent"

        Text {
            anchors.centerIn: parent
            text: "›"
            color: tile.foreground
            font: Theme.h2
        }

        MouseArea {
            id: chevron
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.expanded()
        }
    }
}
