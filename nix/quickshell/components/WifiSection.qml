import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Networking
import ".."

ColumnLayout {
    id: root

    spacing: 7

    Theme { id: theme }

    property var wifiDevices: Networking.devices.values.filter(d => d.type === DeviceType.Wifi)
    property var device: wifiDevices.length > 0 ? wifiDevices[0] : null

    property var networks: {
        const list = (device ? device.networks.values : []).slice();
        list.sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1;
            return (b.signalStrength || 0) - (a.signalStrength || 0);
        });
        return list;
    }

    property var visibleNetworks: networks.slice(0, 6)
    property var pendingNetwork: null
    property string password: ""

    function needsPsk(n) {
        return n && (
            n.security === WifiSecurityType.WpaPsk ||
            n.security === WifiSecurityType.Wpa2Psk ||
            n.security === WifiSecurityType.Sae
        );
    }

    function strengthBars(n) {
        const s = n.signalStrength || 0;
        if (s > 0.75) return "▂▄▆█";
        if (s > 0.50) return "▂▄▆";
        if (s > 0.25) return "▂▄";
        return "▂";
    }

    function startScan() {
        if (device && !device.scannerEnabled)
            device.scannerEnabled = true;
    }

    function stopScan() {
        if (device && device.scannerEnabled)
            device.scannerEnabled = false;
    }

    function connectNetwork(n) {
        if (!n)
            return;

        if (n.connected) {
            n.disconnect();
        } else if (n.known || n.security === WifiSecurityType.Open) {
            n.connect();
        } else if (needsPsk(n)) {
            root.pendingNetwork = n;
            root.password = "";
        }
    }

    function connectPending() {
        if (!pendingNetwork)
            return;
        pendingNetwork.connectWithPsk(password);
        pendingNetwork = null;
        password = "";
    }

    Component.onCompleted: startScan()
    onDeviceChanged: startScan()

    RowLayout {
        Layout.fillWidth: true

        Text {
            text: "wi-fi"
            color: theme.text
            font.family: theme.font
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            implicitWidth: scanLabel.implicitWidth + 14
            implicitHeight: 22
            radius: 11
            color: device && device.scannerEnabled ? Qt.alpha(theme.accent, 0.22) : Qt.alpha(theme.surfaceAlt, 0.7)

            Text {
                id: scanLabel
                anchors.centerIn: parent
                text: device && device.scannerEnabled ? "scanning" : "scan"
                color: theme.textDim
                font.family: theme.font
                font.pixelSize: 10
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: device && (device.scannerEnabled = !device.scannerEnabled)
            }
        }
    }

    Repeater {
        model: ScriptModel { values: root.visibleNetworks }

        delegate: Rectangle {
            id: netRow

            required property var modelData

            Layout.fillWidth: true
            implicitHeight: 34
            radius: 9
            color: modelData.connected ? Qt.alpha(theme.accent, 0.18) : Qt.alpha(theme.surfaceAlt, 0.45)
            border.width: modelData.connected ? 1 : 0
            border.color: Qt.alpha(theme.accent, 0.45)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    text: root.strengthBars(netRow.modelData)
                    color: netRow.modelData.connected ? theme.accent : theme.textDim
                    font.family: theme.font
                    font.pixelSize: 11
                }

                Text {
                    Layout.fillWidth: true
                    text: netRow.modelData.name
                    color: theme.text
                    elide: Text.ElideRight
                    font.family: theme.font
                    font.pixelSize: 12
                }

                Text {
                    text: netRow.modelData.connected ? "connected" : (netRow.modelData.known ? "saved" : (root.needsPsk(netRow.modelData) ? "🔒" : ""))
                    color: netRow.modelData.connected ? theme.green : theme.muted
                    font.family: theme.font
                    font.pixelSize: 10
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.connectNetwork(netRow.modelData)
            }
        }
    }

    Rectangle {
        visible: root.pendingNetwork !== null
        Layout.fillWidth: true
        implicitHeight: 38
        radius: 9
        color: Qt.alpha(theme.surfaceAlt, 0.75)
        border.width: 1
        border.color: Qt.alpha(theme.accent, 0.45)

        RowLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 6

            TextField {
                id: passwordField
                Layout.fillWidth: true
                placeholderText: "password for " + (root.pendingNetwork ? root.pendingNetwork.name : "")
                echoMode: TextInput.Password
                color: theme.text
                placeholderTextColor: theme.muted
                background: Rectangle {
                    color: Qt.alpha(theme.bg, 0.55)
                    radius: 6
                }
                font.family: theme.font
                font.pixelSize: 11
                onTextChanged: root.password = text
                onAccepted: root.connectPending()
                Component.onCompleted: forceActiveFocus()
            }

            Rectangle {
                implicitWidth: connectLabel.implicitWidth + 14
                implicitHeight: 26
                radius: 13
                color: Qt.alpha(theme.accent, 0.25)

                Text {
                    id: connectLabel
                    anchors.centerIn: parent
                    text: "connect"
                    color: theme.accent
                    font.family: theme.font
                    font.pixelSize: 10
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.connectPending()
                }
            }
        }
    }
}
