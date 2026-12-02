import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// macOS-style brightness/volume HUD. It is a tiny, non-focusable
// wlr-layer-shell overlay that fades away on its own. Key bindings (and any
// other script) drive it through:
//
//   quickshell ipc -c control-center call osd show <kind> <value> <muted>
//
// <kind> is "volume", "brightness" or "kbd-brightness"; <value> is 0..100;
// <muted> is 0 or 1.
PanelWindow {
    id: win

    OsdConfig { id: cfg }

    readonly property string pos: cfg.position
    readonly property bool atTop: pos.startsWith("top")
    readonly property bool atBottom: pos.startsWith("bottom")
    readonly property bool atLeft: pos.endsWith("left")
    readonly property bool atRight: pos.endsWith("right")

    anchors {
        top: atTop
        bottom: atBottom
        left: atLeft
        right: atRight
    }
    margins {
        top: atTop ? cfg.margin : 0
        bottom: atBottom ? cfg.margin : 0
        left: atLeft ? cfg.margin : 0
        right: atRight ? cfg.margin : 0
    }

    implicitWidth: pill.width
    implicitHeight: pill.height
    color: "transparent"
    visible: false
    exclusionMode: ExclusionMode.Ignore
    focusable: false

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-osd"

    Theme { id: theme }

    property string kind: "volume"
    property int value: 0
    property int muted: 0
    property bool shown: false

    readonly property string icon: {
        if (kind === "brightness")
            return "☀";
        if (kind === "kbd-brightness")
            return "⌨";
        if (muted === 1 || value === 0)
            return "🔇";
        if (value < 50)
            return "🔉";
        return "🔊";
    }

    readonly property string label: kind === "brightness" ? "brightness" : (kind === "kbd-brightness" ? "keyboard" : (muted === 1 ? "muted" : "volume"))
    readonly property color accent: kind === "brightness" || kind === "kbd-brightness" ? theme.yellow : theme.accent

    function display(nextKind: string, nextValue: int, nextMuted: int): void {
        if (!cfg.osdEnabled)
            return;
        win.kind = nextKind;
        win.value = Math.max(0, Math.min(100, nextValue));
        win.muted = nextMuted;
        win.shown = true;
        win.visible = true;
        hideTimer.restart();
    }

    IpcHandler {
        target: "osd"

        function show(kind: string, value: int, muted: int): void {
            win.display(kind, value, muted);
        }

        function brightness(value: int): void {
            win.display("brightness", value, 0);
        }

        function volume(value: int, muted: int): void {
            win.display("volume", value, muted);
        }
    }

    Timer {
        id: hideTimer
        interval: cfg.timeout
        onTriggered: win.shown = false
    }

    onShownChanged: if (!shown) hideFallback.restart()

    Timer {
        id: hideFallback
        interval: 180
        onTriggered: if (!win.shown) win.visible = false
    }

    Rectangle {
        id: pill

        width: 228
        height: 68
        radius: 18
        color: Qt.alpha(theme.surface, 0.96)
        border.width: 1
        border.color: Qt.alpha(theme.text, 0.14)

        opacity: win.shown ? 1.0 : 0.0
        scale: win.shown ? 1.0 : 0.94
        y: win.shown ? 0 : (win.atTop ? -8 : 8)
        transformOrigin: win.atTop ? Item.Top : Item.Bottom

        Behavior on opacity {
            NumberAnimation { duration: win.shown ? 150 : 220; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: win.shown ? 180 : 220; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            NumberAnimation { duration: win.shown ? 180 : 220; easing.type: Easing.OutCubic }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            Text {
                Layout.preferredWidth: 24
                text: win.icon
                font.pixelSize: 22
                horizontalAlignment: Text.AlignHCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: win.label
                        color: theme.text
                        font.family: theme.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: win.value + "%"
                        color: theme.textDim
                        font.family: theme.font
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 6
                    radius: 3
                    color: Qt.alpha(theme.text, 0.16)

                    Rectangle {
                        width: parent.width * (win.value / 100)
                        height: parent.height
                        radius: 3
                        color: win.accent

                        Behavior on width {
                            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }
}
