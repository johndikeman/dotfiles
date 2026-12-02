import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".."

ColumnLayout {
    id: root

    spacing: 8

    Theme { id: theme }

    // Bind every pipewire node so `.audio`, `.properties` and link
    // information are live for the whole tree.
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    property var nodes: Pipewire.nodes.values
    property var sinks: nodes.filter(n => n.isSink && n.audio && !n.isStream)
    property var sources: nodes.filter(n => !n.isSink && !n.isStream && n.audio)
    property var streams: nodes.filter(n => n.isStream && n.audio)

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    function appName(n) {
        const p = n.properties || {};
        return p["application.name"] || n.description || n.nickname || n.name || "app";
    }

    function appDetail(n) {
        const p = n.properties || {};
        return p["media.name"] || p["media.title"] || "";
    }

    function pulseIndex(n) {
        const p = n.properties || {};
        return p["pulse.index"] || p["object.id"] || n.id;
    }

    function moveStream(n, target) {
        if (!n || !target)
            return;
        mover.command = ["pactl", "move-sink-input", String(pulseIndex(n)), target.name];
        mover.running = true;
    }

    function setDefaultSink(index) {
        if (index >= 0 && index < sinks.length)
            Pipewire.preferredDefaultAudioSink = sinks[index];
    }

    function setDefaultSource(index) {
        if (index >= 0 && index < sources.length)
            Pipewire.preferredDefaultAudioSource = sources[index];
    }

    Process {
        id: mover
        command: []
    }

    // ---- master output -------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: (root.sink && root.sink.audio && root.sink.audio.muted) ? "🔇" : "🔊"
            font.pixelSize: 15

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted
            }
        }

        VolumeSlider {
            Layout.fillWidth: true
            accent: theme.accent
            value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
            onMoved: if (root.sink && root.sink.audio) root.sink.audio.volume = value
        }

        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: Math.round((root.sink && root.sink.audio ? root.sink.audio.volume : 0) * 100) + "%"
            color: theme.textDim
            font.family: theme.font
            font.pixelSize: 10
        }
    }

    // ---- output device -------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "output"
            color: theme.textDim
            font.family: theme.font
            font.pixelSize: 10
        }

        ComboBox {
            id: sinkCombo
            Layout.fillWidth: true
            model: root.sinks.map(s => s.description || s.nickname || s.name)
            currentIndex: root.sinks.indexOf(root.sink)
            onActivated: (index) => root.setDefaultSink(index)

            background: Rectangle {
                implicitHeight: 28
                radius: 8
                color: Qt.alpha(theme.surfaceAlt, 0.55)
                border.width: 1
                border.color: Qt.alpha(theme.text, 0.07)
            }

            contentItem: Text {
                leftPadding: 9
                text: sinkCombo.displayText
                color: theme.text
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                font.family: theme.font
                font.pixelSize: 11
            }
        }
    }

    // ---- input device --------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "input"
            color: theme.textDim
            font.family: theme.font
            font.pixelSize: 10
        }

        ComboBox {
            id: sourceCombo
            Layout.fillWidth: true
            model: root.sources.map(s => s.description || s.nickname || s.name)
            currentIndex: root.sources.indexOf(root.source)
            onActivated: (index) => root.setDefaultSource(index)

            background: Rectangle {
                implicitHeight: 28
                radius: 8
                color: Qt.alpha(theme.surfaceAlt, 0.55)
                border.width: 1
                border.color: Qt.alpha(theme.text, 0.07)
            }

            contentItem: Text {
                leftPadding: 9
                text: sourceCombo.displayText
                color: theme.text
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                font.family: theme.font
                font.pixelSize: 11
            }
        }
    }

    // ---- per-app streams ----------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2

        Text {
            text: "app volume"
            color: theme.text
            font.family: theme.font
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        Item { Layout.fillWidth: true }

        Text {
            text: root.streams.length > 0 ? root.streams.length + " playing" : "nothing playing"
            color: theme.muted
            font.family: theme.font
            font.pixelSize: 10
        }
    }

    Repeater {
        model: ScriptModel { values: root.streams }

        delegate: Rectangle {
            id: streamRow

            required property var modelData

            Layout.fillWidth: true
            implicitHeight: 64
            radius: 10
            color: Qt.alpha(theme.surfaceAlt, 0.40)

            PwNodeLinkTracker {
                id: links
                node: streamRow.modelData
            }

            readonly property var currentSink: links.linkGroups.length > 0 ? links.linkGroups[0].target : root.sink

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 9
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: root.appName(streamRow.modelData)
                        color: theme.text
                        elide: Text.ElideRight
                        font.family: theme.font
                        font.pixelSize: 11
                    }

                    Text {
                        visible: root.appDetail(streamRow.modelData) !== ""
                        text: root.appDetail(streamRow.modelData)
                        color: theme.muted
                        elide: Text.ElideRight
                        Layout.maximumWidth: 110
                        font.family: theme.font
                        font.pixelSize: 9
                    }

                    Text {
                        text: (streamRow.modelData.audio && streamRow.modelData.audio.muted) ? "🔇" : "🔊"
                        font.pixelSize: 11

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (streamRow.modelData.audio) streamRow.modelData.audio.muted = !streamRow.modelData.audio.muted
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7

                    VolumeSlider {
                        Layout.fillWidth: true
                        accent: theme.purple
                        value: streamRow.modelData.audio ? streamRow.modelData.audio.volume : 0
                        onMoved: if (streamRow.modelData.audio) streamRow.modelData.audio.volume = value
                    }

                    ComboBox {
                        id: streamCombo
                        Layout.preferredWidth: 124
                        model: root.sinks.map(s => s.description || s.nickname || s.name)
                        currentIndex: root.sinks.indexOf(streamRow.currentSink)
                        onActivated: (index) => root.moveStream(streamRow.modelData, root.sinks[index])

                        background: Rectangle {
                            implicitHeight: 22
                            radius: 7
                            color: Qt.alpha(theme.bg, 0.45)
                        }

                        contentItem: Text {
                            leftPadding: 7
                            text: streamCombo.displayText
                            color: theme.textDim
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            font.family: theme.font
                            font.pixelSize: 9
                        }
                    }
                }
            }
        }
    }
}
