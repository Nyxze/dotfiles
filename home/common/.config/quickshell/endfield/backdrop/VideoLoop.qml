import QtQuick
import QtMultimedia

// A silent looping video that fills its parent. Kept in a file of its own so a
// machine without Qt Multimedia fails to load this one component, which its
// loader reports, instead of breaking the whole surface.
Item {
    id: root

    property url source

    MediaPlayer {
        id: player

        source: root.source
        loops: MediaPlayer.Infinite
        videoOutput: output
        onSourceChanged: if (source != "")
            play()
        Component.onCompleted: if (source != "")
            play()
    }

    VideoOutput {
        id: output

        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }
}
