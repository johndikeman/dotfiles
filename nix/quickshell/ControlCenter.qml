import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import "components"
import "."

// The animated card itself. It is a wlr-layer-shell overlay anchored to the
// top-right corner of the screen, right below the waybar.
PanelWindow {
    id: win

    property bool shown: false

    signal dismissRequested()
    signal toggleRequested()

    anchors {
        top: true
        right: true
    }
    margins {
        top: 38
        right: 65
    }

    implicitWidth: 380
    implicitHeight: content.implicitHeight + 36
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: shown

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-control-center"

    visible: shown || hideTimer.running

    Theme { id: theme }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery && battery.percentage !== undefined
    readonly property var btAdapter: Bluetooth.defaultAdapter

    property bool nightLightActive: false

    function refreshNightLight(): void {
        nightLightStatus.running = true;
    }

    function toggleNightLight(): void {
        win.nightLightActive = !win.nightLightActive;
        nightLightToggle.command = win.nightLightActive
            ? ["systemctl", "--user", "start", "hyprsunset"]
            : ["systemctl", "--user", "stop", "hyprsunset"];
        nightLightToggle.running = true;
    }

    Process {
        id: nightLightStatus
        command: ["systemctl", "--user", "is-active", "hyprsunset"]
        stdout: StdioCollector {
            onStreamFinished: win.nightLightActive = this.text.trim() === "active"
        }
    }

    Process {
        id: nightLightToggle
        command: []
        onExited: win.refreshNightLight()
    }

    Timer {
        id: nightLightPoll
        interval: 1500
        running: win.shown
        repeat: true
        onTriggered: win.refreshNightLight()
    }

    // Keep the window mapped for a moment while the exit animation plays.
    Timer {
        id: hideTimer
        interval: 230
    }

    HyprlandFocusGrab {
        active: win.shown
        windows: [win]
        onCleared: win.dismissRequested()
    }

    IpcHandler {
        target: "controlCenter"

        function toggle(): void { win.toggleRequested() }
        function open(): void { if (!win.shown) win.toggleRequested() }
        function close(): void { if (win.shown) win.dismissRequested() }
    }

    onShownChanged: {
        if (shown) {
            hideTimer.stop();
            win.refreshNightLight();
            wifi.startScan();
            bt.startScan();
        } else {
            hideTimer.restart();
            wifi.stopScan();
            bt.stopScan();
        }
    }

    Item {
        id: panel

        width: parent.width
        height: parent.height

        opacity: win.shown ? 1.0 : 0.0
        y: win.shown ? 0 : -16
        scale: win.shown ? 1.0 : 0.90
        transformOrigin: Item.TopRight

        Behavior on opacity {
            NumberAnimation { duration: win.shown ? 180 : 110; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            NumberAnimation {
                duration: win.shown ? 420 : 140
                easing.type: win.shown ? Easing.OutBack : Easing.InCubic
                easing.overshoot: 1.6
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: win.shown ? 360 : 140
                easing.type: win.shown ? Easing.OutCubic : Easing.InCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: theme.radius
            color: Qt.alpha(theme.surface, 0.97)
            border.width: 1
            border.color: Qt.alpha(theme.text, 0.13)

            // A soft inner highlight, just for depth.
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: parent.radius - 1
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(theme.white, 0.045)
            }
        }

        ColumnLayout {
            id: content

            x: 18
            y: 18
            width: parent.width - 36
            spacing: 14

            // ---- header -----------------------------------------------
            RowLayout {
                Layout.fillWidth: true

                ColumnLayout {
                    spacing: 0

                    Text {
                        text: Qt.formatDateTime(clock.date, "dddd")
                        color: theme.text
                        font.family: theme.font
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: Qt.formatDateTime(clock.date, "d MMMM · hh:mm")
                        color: theme.muted
                        font.family: theme.font
                        font.pixelSize: 10
                    }
                }

                Item { Layout.fillWidth: true }

                RowLayout {
                    spacing: 5
                    visible: win.hasBattery

                    Text {
                        text: "🔋"
                        font.pixelSize: 13
                    }

                    Text {
                        text: win.hasBattery ? Math.round(win.battery.percentage) + "%" : ""
                        color: theme.textDim
                        font.family: theme.font
                        font.pixelSize: 11
                    }
                }
            }

            // ---- quick toggles ----------------------------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ToggleTile {
                    Layout.fillWidth: true
                    icon: "📶"
                    label: "wi-fi"
                    active: Networking.wifiEnabled
                    accent: theme.accent
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                }

                ToggleTile {
                    Layout.fillWidth: true
                    icon: "ᛒ"
                    label: "bluetooth"
                    active: win.btAdapter && win.btAdapter.enabled
                    accent: theme.purple
                    onClicked: if (win.btAdapter) win.btAdapter.enabled = !win.btAdapter.enabled
                }

                ToggleTile {
                    Layout.fillWidth: true
                    icon: "🎛"
                    label: "effects"
                    accent: theme.green
                    onClicked: Quickshell.execDetached(["easyeffects"])
                }

                ToggleTile {
                    Layout.fillWidth: true
                    icon: "🎚"
                    label: "sound"
                    accent: theme.orange
                    onClicked: Quickshell.execDetached(["pavucontrol"])
                }

                ToggleTile {
                    Layout.fillWidth: true
                    icon: "🌙"
                    label: "night"
                    active: win.nightLightActive
                    accent: theme.yellow
                    onClicked: win.toggleNightLight()
                }

                ToggleTile {
                    Layout.fillWidth: true
                    icon: "⏻"
                    label: "power"
                    accent: theme.red
                    onClicked: {
                        win.dismissRequested();
                        Quickshell.execDetached(["powermenu.sh"]);
                    }
                }
            }

            // ---- screen brightness ------------------------------------
            BrightnessSection {
                Layout.fillWidth: true
                active: win.shown
            }

            // ---- wifi -------------------------------------------------
            WifiSection {
                id: wifi
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.alpha(theme.text, 0.08)
            }

            // ---- bluetooth --------------------------------------------
            BluetoothSection {
                id: bt
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.alpha(theme.text, 0.08)
            }

            // ---- audio ------------------------------------------------
            AudioSection {
                Layout.fillWidth: true
            }

            // ---- footer -----------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2

                Text {
                    text: "super+shift+c toggles this"
                    color: theme.muted
                    font.family: theme.font
                    font.pixelSize: 9
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: "quickshell"
                    color: theme.muted
                    font.family: theme.font
                    font.pixelSize: 9
                }
            }
        }
    }
}
