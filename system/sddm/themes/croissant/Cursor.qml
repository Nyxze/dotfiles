pragma Singleton

import QtQuick

// Shared icon buttons use Cursor for hover feedback. The greeter keeps them static.
QtObject {
    readonly property var item: null

    function claim(target) {}
}
