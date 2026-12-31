import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import ".."

// Screen backlight slider. Hidden on machines with no backlight device.
ColumnLayout {
    id: root

    property bool active: false
    property bool available: false
    property string device: ""
    property int percent: 0
    property int pendingPercent: 0

    spacing: 6
    visible: root.available

    Theme { id: theme }

    function refresh(): void {
        if (!reader.running)
            reader.running = true;
    }

    function parse(text): void {
        let found = false;
        for (const line of text.trim().split("\n")) {
            const parts = line.split(",");
            // brightnessctl -m: id,class,current,percent%,max
            if (parts.length >= 5 && parts[1] === "backlight") {
                root.device = parts[0];
                root.percent = parseInt(parts[3], 10) || 0;
                root.available = true;
                found = true;
                break;
            }
        }
        if (!found)
            root.available = false;
    }

    function setPercent(value): void {
        if (!root.available)
            return;
        root.percent = Math.round(Math.max(0, Math.min(100, value)));
        root.pendingPercent = root.percent;
        setTimer.restart();
    }

    Process {
        id: reader
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }

    Process {
        id: writer
        command: []
    }

    Timer {
        id: setTimer
        interval: 50
        repeat: false
        onTriggered: {
            writer.command = ["brightnessctl", "--device=" + root.device, "set", root.pendingPercent + "%"];
            writer.running = true;
        }
    }

    Timer {
        interval: 2000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    onActiveChanged: if (root.active) refresh()

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "☀"
            font.pixelSize: 15
        }

        VolumeSlider {
            Layout.fillWidth: true
            accent: theme.yellow
            value: root.percent / 100.0
            onMoved: root.setPercent(value * 100)
        }

        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: root.percent + "%"
            color: theme.textDim
            font.family: theme.font
            font.pixelSize: 10
        }
    }
}
