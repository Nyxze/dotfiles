import QtQuick

Item {
    id: root

    property url video
    property url still
    property url orbitModels
    property url orbitFallback

    // A keystroke answers with a faint breath of light on the whole scene.
    property real flash: 0

    function ping() {
        flashAnim.restart();
    }

    readonly property bool hasStill: stillImage.status === Image.Ready

    Orbit {
        anchors.fill: parent
        visible: stillImage.status === Image.Error
        models: root.orbitModels
        fallback: root.orbitFallback
    }

    Image {
        id: stillImage

        anchors.fill: parent
        source: root.still
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }

    Loader {
        id: loop

        anchors.fill: parent
        active: root.hasStill && root.video != ""
        source: "VideoLoop.qml"
        onLoaded: item.source = root.video
    }

    Rectangle {
        anchors.fill: parent
        color: "#E8EDF1"
        opacity: root.flash
    }

    SequentialAnimation {
        id: flashAnim

        NumberAnimation {
            target: root
            property: "flash"
            to: 0.05
            duration: 40
        }
        NumberAnimation {
            target: root
            property: "flash"
            to: 0
            duration: 260
            easing.type: Easing.OutCubic
        }
    }
}
