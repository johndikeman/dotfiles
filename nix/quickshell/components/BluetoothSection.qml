import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import ".."

// macOS-style bluetooth list: adapter state, nearby/saved devices, battery,
// and a one-click "use for audio" action for connected headphones/speakers.
ColumnLayout {
    id: root

    spacing: 7

    Theme { id: theme }

    // Bind the pipewire nodes so we can find the sink a bluetooth device
    // exposes and make it the default output from here.
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    property var adapter: Bluetooth.defaultAdapter
    property var sinks: Pipewire.nodes.values.filter(n => n.isSink && n.audio && !n.isStream)
    property var devices: {
        const list = (adapter ? adapter.devices.values : []).slice();
        list.sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1;
            if (a.bonded !== b.bonded)
                return a.bonded ? -1 : 1;
            return (a.name || a.deviceName || "").localeCompare(b.name || b.deviceName || "");
        });
        return list;
    }

    // Keep the panel compact; connected/saved devices sort to the top.
    property var visibleDevices: (adapter && adapter.enabled)
        ? devices.filter(d => d.name || d.deviceName).slice(0, 5)
        : []
    property var pendingDevice: null

    function normalise(value) {
        return String(value || "").toLowerCase().replace(/[^a-z0-9]/g, "");
    }

    function sinkFor(device) {
        if (!device)
            return null;

        const address = normalise(device.address);
        const name = normalise(device.name || device.deviceName);
        for (let i = 0; i < sinks.length; i++) {
            const sink = sinks[i];
            const props = sink.properties || {};
            const haystack = [
                sink.name,
                sink.description,
                sink.nickname,
                props["device.name"],
                props["node.name"],
                props["api.bluez5.address"],
                props["bluetooth.address"],
                props["device.string"]
            ].map(normalise).join(" ");

            if (address && haystack.includes(address))
                return sink;
            if (name.length > 3 && haystack.includes(name))
                return sink;
        }
        return null;
    }

    function isDefaultSink(sink) {
        return !!(sink && Pipewire.defaultAudioSink
            && sink.id === Pipewire.defaultAudioSink.id);
    }

    function useSink(device) {
        const sink = sinkFor(device);
        if (sink)
            Pipewire.preferredDefaultAudioSink = sink;
    }

    function iconFor(device) {
        const icon = device ? (device.icon || "") : "";
        if (icon.indexOf("head") !== -1)
            return "🎧";
        if (icon.indexOf("audio") !== -1)
            return "🔊";
        if (icon.indexOf("keyboard") !== -1)
            return "⌨";
        if (icon.indexOf("mouse") !== -1)
            return "🖱";
        if (icon.indexOf("phone") !== -1)
            return "📱";
        if (icon.indexOf("computer") !== -1)
            return "💻";
        if (icon.indexOf("gaming") !== -1)
            return "🎮";
        return "ᛒ";
    }

    function statusFor(device) {
        if (!device)
            return "";
        if (device.pairing || (pendingDevice && pendingDevice.address === device.address))
            return "pairing…";
        if (device.connected) {
            const sink = sinkFor(device);
            if (isDefaultSink(sink))
                return "audio output";
            return "connected";
        }
        if (device.bonded || device.paired)
            return "saved";
        if (device.blocked)
            return "blocked";
        return "nearby";
    }

    function batteryFor(device) {
        if (!device || !device.batteryAvailable)
            return "";
        return Math.round(device.battery * 100) + "%";
    }

    function startScan() {
        if (adapter && adapter.enabled && !adapter.discovering)
            adapter.discovering = true;
    }

    function stopScan() {
        if (adapter && adapter.discovering)
            adapter.discovering = false;
    }

    function activate(device) {
        if (!device)
            return;

        if (device.connected) {
            device.disconnect();
        } else if (device.pairing) {
            device.cancelPair();
        } else if (device.paired || device.bonded) {
            device.connect();
        } else {
            root.pendingDevice = device;
            device.pair();
        }
    }

    onPendingDeviceChanged: {
        if (pendingDevice)
            pairTimeout.restart();
        else
            pairTimeout.stop();
    }

    Connections {
        target: root.pendingDevice
        ignoreUnknownSignals: true

        function onPairedChanged() {
            if (!root.pendingDevice)
                return;
            if (root.pendingDevice.paired || root.pendingDevice.bonded) {
                root.pendingDevice.connect();
                root.pendingDevice = null;
            }
        }

        function onConnectedChanged() {
            if (root.pendingDevice && root.pendingDevice.connected)
                root.pendingDevice = null;
        }
    }

    Timer {
        id: pairTimeout
        interval: 20000
        onTriggered: root.pendingDevice = null
    }

    // ---- header ---------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true

        Text {
            text: "bluetooth"
            color: theme.text
            font.family: theme.font
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        Item { Layout.fillWidth: true }

        Text {
            visible: root.adapter === null
            text: "no adapter"
            color: theme.muted
            font.family: theme.font
            font.pixelSize: 10
        }

        Rectangle {
            visible: root.adapter !== null
            implicitWidth: scanLabel.implicitWidth + 14
            implicitHeight: 22
            radius: 11
            color: root.adapter && root.adapter.enabled
                ? (root.adapter.discovering ? Qt.alpha(theme.purple, 0.24) : Qt.alpha(theme.surfaceAlt, 0.7))
                : Qt.alpha(theme.surfaceAlt, 0.7)

            Text {
                id: scanLabel
                anchors.centerIn: parent
                text: !root.adapter ? "" : (!root.adapter.enabled ? "turn on" : (root.adapter.discovering ? "scanning" : "scan"))
                color: root.adapter && root.adapter.enabled ? theme.textDim : theme.muted
                font.family: theme.font
                font.pixelSize: 10
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!root.adapter)
                        return;
                    if (!root.adapter.enabled)
                        root.adapter.enabled = true;
                    else
                        root.adapter.discovering = !root.adapter.discovering;
                }
            }
        }
    }

    Text {
        visible: root.adapter !== null && !root.adapter.enabled
        Layout.fillWidth: true
        text: "bluetooth is off"
        color: theme.muted
        font.family: theme.font
        font.pixelSize: 10
    }

    Text {
        visible: root.adapter !== null && root.adapter.enabled && root.visibleDevices.length === 0
        Layout.fillWidth: true
        text: root.adapter && root.adapter.discovering ? "looking for devices…" : "no devices found"
        color: theme.muted
        font.family: theme.font
        font.pixelSize: 10
    }

    Repeater {
        model: ScriptModel { values: root.visibleDevices }

        delegate: Rectangle {
            id: deviceRow

            required property var modelData

            readonly property var sink: root.sinkFor(modelData)
            readonly property bool audioReady: modelData.connected && sink !== null

            Layout.fillWidth: true
            implicitHeight: 42
            radius: 9
            color: modelData.connected
                ? Qt.alpha(theme.purple, 0.18)
                : Qt.alpha(theme.surfaceAlt, 0.45)
            border.width: modelData.connected ? 1 : 0
            border.color: Qt.alpha(theme.purple, 0.45)

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activate(deviceRow.modelData)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    text: root.iconFor(deviceRow.modelData)
                    font.pixelSize: 15
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: deviceRow.modelData.name || deviceRow.modelData.deviceName || deviceRow.modelData.address
                        color: theme.text
                        elide: Text.ElideRight
                        font.family: theme.font
                        font.pixelSize: 11
                    }

                    RowLayout {
                        spacing: 5

                        Text {
                            text: root.statusFor(deviceRow.modelData)
                            color: deviceRow.modelData.connected ? theme.purple : theme.muted
                            font.family: theme.font
                            font.pixelSize: 9
                        }

                        Text {
                            visible: root.batteryFor(deviceRow.modelData) !== ""
                            text: "· " + root.batteryFor(deviceRow.modelData)
                            color: theme.textDim
                            font.family: theme.font
                            font.pixelSize: 9
                        }
                    }
                }

                Rectangle {
                    visible: deviceRow.audioReady
                    implicitWidth: audioLabel.implicitWidth + 14
                    implicitHeight: 22
                    radius: 11
                    color: root.isDefaultSink(deviceRow.sink)
                        ? Qt.alpha(theme.green, 0.22)
                        : Qt.alpha(theme.bg, 0.45)

                    Text {
                        id: audioLabel
                        anchors.centerIn: parent
                        text: root.isDefaultSink(deviceRow.sink) ? "output" : "use audio"
                        color: root.isDefaultSink(deviceRow.sink) ? theme.green : theme.textDim
                        font.family: theme.font
                        font.pixelSize: 9
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.useSink(deviceRow.modelData)
                    }
                }
            }

        }
    }
}
