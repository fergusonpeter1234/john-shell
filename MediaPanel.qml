import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// Caelestia-inspired morphing media player panel with glowing album art,
// live audio oscillator / frequency visualizer (cava runs ONLY while panel is open),
// seekable progress bar, and playback controls.
Item {
    id: root

    required property var media
    property real uiScale: 1.0
    property var bars: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    signal dismissed()

    implicitWidth: Math.round(380 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(32 * uiScale)

    function reset() { root.forceActiveFocus() }
    function fmtTime(sec) {
        const s = Math.max(0, Math.floor(sec || 0))
        const m = Math.floor(s / 60)
        const r = s % 60
        return m + ":" + (r < 10 ? "0" + r : r)
    }

    Keys.onEscapePressed: dismissed()
    Keys.onSpacePressed: if (media) media.toggle()

    // Live audio oscillator via cava — only active while this panel is open & playing (0 idle RAM!)
    Process {
        id: cavaProc
        running: root.visible && (root.media?.playing ?? false)
        command: ["cava", "-p", Qt.resolvedUrl("./scripts/cava-mini.conf").toString().replace(/^file:\/\//, "")]
        stdout: SplitParser {
            onRead: line => {
                const raw = line.trim().split(";").filter(Boolean)
                if (raw.length < 4) return
                const out = []
                for (let i = 0; i < 28; i++) {
                    const v = parseInt(raw[i] ?? "0") || 0
                    out.push(Math.max(0.06, Math.min(1.0, v / 100.0)))
                }
                root.bars = out
            }
        }
        onRunningChanged: {
            if (!running) root.bars = [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
        }
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: Math.round(16 * root.uiScale)
        spacing: Math.round(12 * root.uiScale)

        // Top row: Glowing album cover + track info
        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(14 * root.uiScale)

            Item {
                width: Math.round(76 * root.uiScale)
                height: width

                // Soft accent glow behind cover art
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 4; height: parent.height - 4
                    radius: Math.round(12 * root.uiScale)
                    color: Theme.colors.accent
                    opacity: (root.media?.playing ?? false) ? 0.45 : 0.18
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 24; autoPaddingEnabled: true }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Math.round(12 * root.uiScale)
                    clip: true
                    color: Qt.rgba(0, 0, 0, 0.35)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.16)

                    Image {
                        id: artImg
                        anchors.fill: parent
                        source: root.media?.art ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        visible: source != "" && status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !artImg.visible
                        text: "\uF001"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(24 * root.uiScale)
                        color: Theme.colors.muted
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(3 * root.uiScale)

                Text {
                    Layout.fillWidth: true
                    text: root.media?.active ? root.media.title : "Nothing playing"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(14 * root.uiScale)
                    font.weight: Font.DemiBold
                    color: Theme.colors.fg
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: root.media?.artist ?? ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(11 * root.uiScale)
                    color: Theme.colors.muted
                    elide: Text.ElideRight
                    visible: text !== ""
                }
                Text {
                    visible: root.media?.active ?? false
                    text: (root.media?.playing ? "Playing" : "Paused")
                        + (root.media?.player?.identity ? (" · " + root.media.player.identity) : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(9 * root.uiScale)
                    color: Theme.colors.accent
                }
            }
        }

        // Caelestia-style live audio oscillator visualizer
        Rectangle {
            Layout.fillWidth: true
            height: Math.round(42 * root.uiScale)
            radius: Math.round(10 * root.uiScale)
            color: Qt.rgba(0, 0, 0, 0.24)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            clip: true

            Row {
                anchors.centerIn: parent
                spacing: Math.round(4 * root.uiScale)
                height: parent.height - Math.round(12 * root.uiScale)

                Repeater {
                    model: 28
                    Rectangle {
                        required property int index
                        readonly property real amp: root.bars[index] ?? 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(3, Math.round(5 * root.uiScale))
                        height: Math.max(4, Math.round(parent.height * Math.max(0.12, amp)))
                        radius: width / 2
                        color: Theme.colors.accent
                        opacity: 0.4 + 0.6 * amp
                        Behavior on height { NumberAnimation { duration: 65; easing.type: Easing.OutQuad } }
                    }
                }
            }
        }

        // Progress bar + time readout
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Math.round(4 * root.uiScale)

            Item {
                Layout.fillWidth: true
                height: Math.round(12 * root.uiScale)
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: Math.round(5 * root.uiScale); radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.14)
                    Rectangle {
                        width: parent.width * (root.media?.progress ?? 0)
                        height: parent.height; radius: parent.radius
                        color: Theme.colors.accent
                        Behavior on width { NumberAnimation { duration: 150 } }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (root.media?.player && root.media.player.canSeek && root.media.length > 0) {
                            root.media.player.position = (mouse.x / Math.max(1, width)) * root.media.length
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: root.fmtTime(root.media?.position); font.family: Theme.fontFamily; font.pixelSize: Math.round(9 * root.uiScale); color: Theme.colors.muted }
                Item { Layout.fillWidth: true }
                Text { text: root.fmtTime(root.media?.length); font.family: Theme.fontFamily; font.pixelSize: Math.round(9 * root.uiScale); color: Theme.colors.muted }
            }
        }

        // Playback controls
        Row {
            Layout.alignment: Qt.AlignHCenter
            spacing: Math.round(18 * root.uiScale)

            component MediaBtn: Rectangle {
                property string glyph: ""
                property bool primary: false
                signal clicked()
                width: Math.round((primary ? 42 : 32) * root.uiScale)
                height: width
                radius: primary ? width / 2 : Math.round(9 * root.uiScale)
                anchors.verticalCenter: parent.verticalCenter
                color: primary ? Theme.colors.accent : (bm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                layer.enabled: primary
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.colors.accent; shadowBlur: 0.7; shadowOpacity: 0.5; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                Text {
                    anchors.centerIn: parent
                    text: glyph
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round((primary ? 15 : 12) * root.uiScale)
                    color: primary ? Theme.colors.accentText : Theme.colors.fg
                }
                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
            }

            MediaBtn { glyph: "\uF048"; onClicked: root.media.prev() }
            MediaBtn { glyph: root.media?.playing ? "\uF04C" : "\uF04B"; primary: true; onClicked: root.media.toggle() }
            MediaBtn { glyph: "\uF051"; onClicked: root.media.next() }
        }
    }
}
