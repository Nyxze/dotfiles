import QtQuick

// The login scene: a black hole rendered ahead of time (scripts/build-blackhole.sh),
// played as a seamless loop. The still is what shows first and what stays when
// the video is missing or cannot play; with neither, the old orbit takes over so
// a machine that has not built the scene still has a backdrop.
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
