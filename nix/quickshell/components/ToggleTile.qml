import QtQuick
import QtQuick.Layouts

import ".."
// Rounded control-center tile used for wifi / bluetooth / shortcuts.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    property color accent: "#8aadf4"
    signal clicked()

    Theme { id: theme }

    implicitWidth: 64
    implicitHeight: 72
    Layout.minimumWidth: 0
    radius: theme.smallRadius
    color: active ? Qt.alpha(accent, 0.24) : Qt.alpha(theme.surfaceAlt, 0.55)
    border.width: 1
    border.color: active ? Qt.alpha(accent, 0.65) : Qt.alpha(theme.text, 0.08)

    Column {
        anchors.centerIn: parent
        spacing: 3

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.icon
            font.pixelSize: 22
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.label
            color: root.active ? root.accent : theme.text
            font.family: theme.font
            font.pixelSize: 10
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
