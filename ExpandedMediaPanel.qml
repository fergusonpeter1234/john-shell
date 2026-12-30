import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Expanded media player morphed smoothly from the compact MediaPanel on right-click:
// spinning vinyl record with audio-reactive glow, 28-bar glowing cava spectrum oscillator,
// glowing seek slider, Shuffle/Prev/Play/Next/Loop controls, Speed presets, and Volume/Boost.
Item {
    id: root

    required property var media
    property int volume: 0
    property bool muted: false
    property var bars: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
    property real spin: 0
    property bool boosted: volume > 100
    property real playbackRate: 1.0

    signal collapseRequested()
    signal volumeChangedByUser(real value)
    signal muteToggled()
    signal dismissed()

    readonly property color base: Theme.colors.barGlass ?? Theme.colors.accent ?? "#61619f"
    readonly property color accent: Qt.hsla(base.hslHue, Math.max(base.hslSaturation, 0.45), Math.max(base.hslLightness, 0.62), 1)
    readonly property color accentLight: Qt.rgba(accent.r + (1 - accent.r) * 0.42, accent.g + (1 - accent.g) * 0.42, accent.b + (1 - accent.b) * 0.42, 1)
    readonly property color textCol: Theme.colors.fg ?? "#ffffff"
    readonly property color textDim: Qt.rgba(textCol.r, textCol.g, textCol.b, 0.62)

    readonly property real bass: {
        if (!bars.length) return 0
        return ((bars[0] ?? 0) + (bars[1] ?? 0) + (bars[2] ?? 0) + (bars[3] ?? 0)) / 4
    }

    implicitWidth: 620
    implicitHeight: 308

    function reset() {
        playbackRate = (media?.player && media.player.rate) ? media.player.rate : 1.0
        root.forceActiveFocus()
    }

    function setRate(r) {
        playbackRate = r
        if (media?.player && media.player.rateSupported) media.player.rate = r
    }

    Keys.onEscapePressed: dismissed()
    Keys.onSpacePressed: if (media) media.toggle()

    // Spinning vinyl record animation
    FrameAnimation {
        running: root.visible && (root.media?.playing ?? false)
        onTriggered: root.spin = (root.spin + 24 * Math.min(frameTime, 0.05) * root.playbackRate) % 360
    }

    // On-demand 28-bar cava audio spectrum (0 idle RAM when closed)
    Process {
        running: root.visible && (root.media?.playing ?? false)
        command: ["cava", "-p", Qt.resolvedUrl("./scripts/cava-mini.conf").toString().replace(/^file:\/\//, "")]
        stdout: SplitParser {
            onRead: line => {
                const raw = line.trim().split(";").filter(Boolean)
                if (raw.length < 4) return
                const out = []
                for (let i = 0; i < 28; i++) out.push(Math.max(0.05, Math.min(1.0, (parseInt(raw[i] ?? "0") || 0) / 100.0)))
                root.bars = out
            }
        }
        onRunningChanged: if (!running) root.bars = [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
    }

    // Right-click anywhere on the expanded player collapses back to the small pill
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: root.collapseRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // ── Top Section: Spinning Vinyl + Track Info + Live 28-Bar Spectrum ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 18

            // Spinning Vinyl Record with audio-reactive glow
            Item {
                width: 118
                height: 118

                // Audio-reactive pulsing glow halo
                Rectangle {
                    anchors.centerIn: parent
                    width: 112 + 16 * root.bass
                    height: width
                    radius: width / 2
                    color: root.accent
                    opacity: (root.media?.playing ?? false) ? (0.36 + 0.35 * root.bass) : 0.18
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 36; autoPaddingEnabled: true }
                }

                // Vinyl disc
                ClippingRectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#111114"
                    border.width: 2
                    border.color: Qt.rgba(1, 1, 1, 0.18)
                    rotation: root.spin

                    Image {
                        id: discArt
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
                        visible: !discArt.visible
                        text: "\uF001"
                        font.family: Theme.fontFamily
                        font.pixelSize: 34
                        color: root.textDim
                    }

                    // Center spindle hole (vinyl look)
                    Rectangle {
                        anchors.centerIn: parent
                        width: 22; height: 22; radius: 11
                        color: Qt.rgba(0.06, 0.06, 0.08, 0.92)
                        border.width: 2
                        border.color: Qt.rgba(1, 1, 1, 0.28)
                    }
                }
            }

            // Right side: Track info + Spectrum oscillator
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: root.media?.active ? root.media.title : "Nothing playing"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                            font.weight: Font.Bold
                            color: root.textCol
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: (root.media?.artist || "Unknown artist") + (root.media?.player?.identity ? (" · " + root.media.player.identity) : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: root.textDim
                            elide: Text.ElideRight
                        }
                    }

                    // Collapse back to compact island button
                    Rectangle {
                        width: 28; height: 28; radius: 14
                        color: cm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.07)
                        Text { anchors.centerIn: parent; text: "\uF066"; font.family: Theme.fontFamily; font.pixelSize: 11; color: root.textDim }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.collapseRequested() }
                    }
                }

                // Glowing 28-bar frequency oscillator
                Rectangle {
                    Layout.fillWidth: true
                    height: 58
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.24)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                    clip: true

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        height: parent.height - 14

                        Repeater {
                            model: 28
                            Rectangle {
                                required property int index
                                readonly property real amp: root.bars[index] ?? 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: Math.max(4, Math.round(parent.height * Math.max(0.1, amp)))
                                radius: 3
                                color: amp > 0.72 ? root.accentLight : root.accent
                                opacity: 0.4 + 0.6 * amp
                                Behavior on height { NumberAnimation { duration: 20; easing.type: Easing.OutQuad } }
                            }
                        }
                    }
                }
            }
        }

        // ── Glowing Interactive Seek Slider ──
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Item {
                id: seekTrack
                Layout.fillWidth: true
                height: 20
                readonly property real frac: root.media ? root.media.progress : 0

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 6; radius: 3
                    color: Qt.rgba(1, 1, 1, 0.14)
                    Rectangle {
                        width: parent.width * seekTrack.frac
                        height: parent.height; radius: 3
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.alpha(root.accent, 0.55) }
                            GradientStop { position: 1; color: root.accentLight }
                        }
                    }
                }

                // Glowing playhead thumb
                Rectangle {
                    width: 14; height: 14; radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * seekTrack.frac - width / 2))
                    color: "#ffffff"
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.accent; shadowBlur: 0.85; shadowOpacity: 0.8; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function seekAt(mx) {
                        const f = Math.max(0, Math.min(1, mx / Math.max(1, width)))
                        if (root.media) root.media.seekTo(f)
                    }
                    onPressed: m => seekAt(m.x)
                    onPositionChanged: m => { if (pressed) seekAt(m.x) }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: root.media ? root.media.clock(root.media.position) : "0:00"; font.family: Theme.fontFamily; font.pixelSize: 10; color: root.textDim }
                Item { Layout.fillWidth: true }
                Text { text: root.media ? root.media.clock(root.media.length) : "0:00"; font.family: Theme.fontFamily; font.pixelSize: 10; color: root.textDim }
            }
        }

        // ── Bottom Bar: Transport Buttons + Audio Effects (Speed, Boost, Volume) ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Transport controls
            Row {
                spacing: 8
                component CtrlBtn: Rectangle {
                    property string glyph: ""
                    property bool primary: false
                    property bool lit: false
                    signal clicked()
                    width: primary ? 44 : 32
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: primary ? root.accent : lit ? Qt.alpha(root.accent, 0.28) : (bm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                    border.width: lit ? 1 : 0
                    border.color: root.accent
                    layer.enabled: primary
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.accent; shadowBlur: 0.75; shadowOpacity: 0.55; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                    Text {
                        anchors.centerIn: parent
                        text: glyph
                        font.family: Theme.fontFamily
                        font.pixelSize: primary ? 15 : 12
                        color: primary ? Qt.darker(root.accent, 3.2) : lit ? root.accent : root.textCol
                    }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
                }

                CtrlBtn {
                    glyph: "\uF074"
                    lit: root.media?.player?.shuffle ?? false
                    onClicked: if (root.media?.player && root.media.player.shuffleSupported) root.media.player.shuffle = !root.media.player.shuffle
                }
                CtrlBtn { glyph: "\uF048"; onClicked: if (root.media) root.media.prev() }
                CtrlBtn { glyph: (root.media?.playing ?? false) ? "\uF04C" : "\uF04B"; primary: true; onClicked: if (root.media) root.media.toggle() }
                CtrlBtn { glyph: "\uF051"; onClicked: if (root.media) root.media.next() }
            }

            Item { Layout.fillWidth: true }

            // Speed & Audio Effects pills
            Row {
                spacing: 4
                Repeater {
                    model: [0.75, 1.0, 1.25, 1.5]
                    Rectangle {
                        required property real modelData
                        readonly property bool on: Math.abs(root.playbackRate - modelData) < 0.05
                        width: 42; height: 26; radius: 13
                        color: on ? root.accent : Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            anchors.centerIn: parent
                            text: modelData + "×"
                            font.family: Theme.fontFamily; font.pixelSize: 10
                            font.weight: on ? Font.DemiBold : Font.Normal
                            color: on ? Qt.darker(root.accent, 3.2) : root.textDim
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.setRate(modelData) }
                    }
                }

                // Volume Boost (150%) pill
                Rectangle {
                    width: 52; height: 26; radius: 13
                    color: root.volume > 100 ? root.accent : Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        anchors.centerIn: parent
                        text: root.volume > 100 ? "150%" : "Boost"
                        font.family: Theme.fontFamily; font.pixelSize: 10
                        font.weight: root.volume > 100 ? Font.DemiBold : Font.Normal
                        color: root.volume > 100 ? Qt.darker(root.accent, 3.2) : root.textDim
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.volumeChangedByUser(root.volume > 100 ? 1.0 : 1.5)
                    }
                }

                // Mute pill
                Rectangle {
                    width: 30; height: 26; radius: 13
                    color: root.muted ? Qt.alpha(Theme.colors.crit, 0.35) : Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        anchors.centerIn: parent
                        text: root.muted ? "\uF026" : "\uF028"
                        font.family: Theme.fontFamily; font.pixelSize: 11
                        color: root.muted ? Theme.colors.crit : root.textCol
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.muteToggled() }
                }
            }
        }
    }
}
