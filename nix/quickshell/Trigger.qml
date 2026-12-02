import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Networking

// Always-visible top-right pill. Click it (or hit SUPER+SHIFT+C) to open
// the control center below it.
PanelWindow {
    id: root

    signal toggled()

    anchors {
        top: true
        right: true
    }
    margins {
        top: 56
        right: 12
    }

    implicitWidth: pill.width
    implicitHeight: 38
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: false

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-trigger"

    Theme { id: theme }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
    readonly property string volumeIcon: (muted || volume === 0) ? "🔇" : (volume < 0.5 ? "🔉" : "🔊")
    readonly property string wifiIcon: Networking.wifiEnabled ? "📶" : "📵"
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery && battery.percentage !== undefined

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Rectangle {
        id: pill

        width: row.implicitWidth + 28
        height: parent.height
        radius: height / 2
        color: Qt.alpha(theme.surface, 0.90)
        border.width: 1
        border.color: Qt.alpha(theme.text, 0.12)

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 10

            Text {
                text: root.wifiIcon
                font.pixelSize: 14
                opacity: Networking.wifiEnabled ? 1.0 : 0.55
            }

            Text {
                text: root.volumeIcon
                font.pixelSize: 14
            }

            Text {
                visible: root.hasBattery
                text: root.hasBattery ? Math.round(root.battery.percentage) + "%" : ""
                color: theme.textDim
                font.family: theme.font
                font.pixelSize: 12
            }

            Text {
                text: Qt.formatDateTime(clock.date, "ddd hh:mm")
                color: theme.text
                font.family: theme.font
                font.pixelSize: 12
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggled()
        }
    }
}
