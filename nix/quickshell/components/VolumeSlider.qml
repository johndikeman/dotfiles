import QtQuick
import QtQuick.Controls

import ".."
Slider {
    id: root

    property color accent: "#8aadf4"

    Theme { id: theme }

    implicitHeight: 22

    background: Rectangle {
        x: 0
        y: (parent.height - height) / 2
        width: parent.width
        height: 4
        radius: 2
        color: Qt.alpha(theme.text, 0.14)

        Rectangle {
            width: root.visualPosition * parent.width
            height: parent.height
            radius: 2
            color: root.accent
        }
    }

    handle: Rectangle {
        x: Math.round((parent.width - width) * root.visualPosition)
        y: (parent.height - height) / 2
        width: 12
        height: 12
        radius: 6
        color: theme.text
        border.width: 2
        border.color: root.accent
    }
}
