import QtQuick

Item {
    id: camera

    property url source
    property real progress: 0
    property real closeZoom: 1
    property point focalPoint: Qt.point(0.5, 0.5)
    readonly property bool ready: picture.status === Image.Ready
    readonly property bool failed: picture.status === Image.Error
    readonly property rect closeupRect: Qt.rect(
        picture.x + (focalPoint.x - 0.5 / closeZoom) * picture.width,
        picture.y + (focalPoint.y - 0.5 / closeZoom) * picture.height,
        picture.width / closeZoom,
        picture.height / closeZoom
    )

    clip: true

    Image {
        id: picture

        readonly property real cover: sourceSize.width > 0 && sourceSize.height > 0
            ? Math.max(camera.width / sourceSize.width, camera.height / sourceSize.height) : 1
        readonly property real zoom: 1 + (camera.closeZoom - 1) * (1 - camera.progress)
        readonly property real centerX: 0.5 + (camera.focalPoint.x - 0.5) * (1 - camera.progress)
        readonly property real centerY: 0.5 + (camera.focalPoint.y - 0.5) * (1 - camera.progress)

        source: camera.source
        asynchronous: true
        width: sourceSize.width * cover * zoom
        height: sourceSize.height * cover * zoom
        x: Math.max(camera.width - width, Math.min(0, camera.width / 2 - centerX * width))
        y: Math.max(camera.height - height, Math.min(0, camera.height / 2 - centerY * height))
    }
}
