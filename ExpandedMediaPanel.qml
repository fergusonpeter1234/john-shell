import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris

// Heavily riced Expanded Media Control Deck:
//   • Blurred ambient album-art backdrop tinted to the playing track
//   • Spinning vinyl record with grooves, animated tonearm stylus, & bass-reactive halo
//   • 3-mode 60fps low-latency audio visualizer (Bars w/ peak-hold, Mirror Wave, Glow Dots)
//   • Multi-player switcher pills (switch between drift, FreeTube, browser, Spotify, etc.)
//   • Glowing seek slider w/ -10s / +10s skip, Shuffle, Loop (Off/All/One), Speed (0.5x–2x)
//   • Inline Volume slider (up to 150% Boost), Mute, and Copy Track button
Item {
    id: root

    required property var media
    property int volume: 0
    property bool muted: false
    property int vizMode: 0            // 0: Bars+Peaks, 1: Mirror Wave, 2: Glow Dots
    property var bars: new Array(32).fill(0)
    property var peaks: new Array(32).fill(0)
    property real spin: 0
    property real playbackRate: 1.0
    property bool copied: false

    signal collapseRequested()
    signal volumeChangedByUser(real value)
    signal muteToggled()
    signal dismissed()

    readonly property color base: Theme.colors.barGlass ?? Theme.colors.accent ?? "#61619f"
    readonly property color accent: Qt.hsla(base.hslHue, Math.max(base.hslSaturation, 0.5), Math.max(base.hslLightness, 0.64), 1)
    readonly property color accentLight: Qt.rgba(accent.r + (1 - accent.r) * 0.45, accent.g + (1 - accent.g) * 0.45, accent.b + (1 - accent.b) * 0.45, 1)
    readonly property color accentAlt: Qt.hsla((accent.hslHue + 0.08) % 1.0, Math.min(1, accent.hslSaturation + 0.1), 0.72, 1)
    readonly property color textCol: Theme.colors.fg ?? "#ffffff"
    readonly property color textDim: Qt.rgba(textCol.r, textCol.g, textCol.b, 0.65)
    readonly property bool isPlaying: root.media?.playing ?? false

    readonly property real bass: {
        if (!bars.length) return 0
        return ((bars[0] ?? 0) + (bars[1] ?? 0) + (bars[2] ?? 0) + (bars[3] ?? 0)) / 4
    }

    implicitWidth: 680
    implicitHeight: 386

    function reset() {
        playbackRate = (media?.player && media.player.rate) ? media.player.rate : 1.0
        copied = false
        root.forceActiveFocus()
    }

    function setRate(r) {
        playbackRate = r
        if (media?.player && media.player.rateSupported) media.player.rate = r
    }

    function cycleLoop() {
        const p = media?.player
        if (!p || !p.loopSupported) return
        if (p.loopState === MprisLoopState.None) p.loopState = MprisLoopState.Playlist
        else if (p.loopState === MprisLoopState.Playlist) p.loopState = MprisLoopState.Track
        else p.loopState = MprisLoopState.None
    }

    function copyTrack() {
        if (!media || !media.active) return
        const txt = media.artist ? (media.artist + " - " + media.title) : media.title
        Quickshell.execDetached(["wl-copy", "--", txt])
        copied = true
        copyReset.restart()
    }

    Timer { id: copyReset; interval: 1600; onTriggered: root.copied = false }

    Keys.onEscapePressed: dismissed()
    Keys.onSpacePressed: if (media) media.toggle()
    Keys.onLeftPressed: if (media) media.seekBy(-5)
    Keys.onRightPressed: if (media) media.seekBy(5)

    // Smooth vinyl spin + peak-hold gravity decay
    FrameAnimation {
        running: root.visible && (root.isPlaying || root.peaks.some(v => v > 0.02))
        onTriggered: {
            const dt = Math.min(frameTime, 0.05)
            if (root.isPlaying) root.spin = (root.spin + 26 * dt * root.playbackRate) % 360
            const nextPeaks = []
            for (let i = 0; i < 32; i++) {
                const cur = root.bars[i] ?? 0
                const p = root.peaks[i] ?? 0
                nextPeaks.push(cur >= p ? cur : Math.max(0, p - 1.15 * dt))
            }
            root.peaks = nextPeaks
        }
    }

    // On-demand 60fps low-latency cava (32 bars) — 0 idle RAM when closed
    Process {
        running: root.visible && root.isPlaying
        command: ["cava", "-p", Qt.resolvedUrl("./scripts/cava-mini.conf").toString().replace(/^file:\/\//, "")]
        stdout: SplitParser {
            onRead: line => {
                const raw = line.trim().split(";").filter(Boolean)
                if (raw.length < 4) return
                const out = []
                for (let i = 0; i < 32; i++) out.push(Math.max(0.04, Math.min(1.0, (parseInt(raw[i] ?? "0") || 0) / 100.0)))
                root.bars = out
            }
        }
        onRunningChanged: if (!running) root.bars = new Array(32).fill(0)
    }

    // ── Ambient Blurred Album-Art Backdrop ──
    ClippingRectangle {
        anchors.fill: parent
        radius: 24
        color: "transparent"

        Image {
            anchors.fill: parent
            source: root.media?.art ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            opacity: source != "" && status === Image.Ready ? (0.18 + 0.08 * root.bass) : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 56; saturation: 0.35 }
        }

        // Subtle dark gradient veil so text stays razor-crisp
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.14) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.38) }
            }
        }
    }

    // Right-click collapses back to compact pill
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: root.collapseRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // ── Header: Multi-Player Switcher Pills + Copy + Viz Mode + Collapse ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Row {
                spacing: 6
                Repeater {
                    model: Mpris.players.values
                    Rectangle {
                        required property var modelData
                        readonly property bool sel: root.media?.player === modelData
                        width: plTxt.implicitWidth + 18
                        height: 24
                        radius: 12
                        color: sel ? root.accent : (plm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                        layer.enabled: sel
                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.accent; shadowBlur: 0.6; shadowOpacity: 0.45; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }

                        Text {
                            id: plTxt
                            anchors.centerIn: parent
                            text: (modelData.isPlaying ? "\uF04B " : "") + (modelData.identity || "Player")
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: sel ? Font.DemiBold : Font.Normal
                            color: sel ? Qt.darker(root.accent, 3.2) : root.textDim
                        }
                        MouseArea { id: plm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.media.selectPlayer(modelData) }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Cycle visualizer mode pill
            Rectangle {
                width: vmTxt.implicitWidth + 16; height: 24; radius: 12
                color: vmm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                Text {
                    id: vmTxt
                    anchors.centerIn: parent
                    text: ["\uF080 Bars", "\uF1FE Wave", "\uF111 Dots"][root.vizMode]
                    font.family: Theme.fontFamily; font.pixelSize: 10; color: root.accentLight
                }
                MouseArea { id: vmm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.vizMode = (root.vizMode + 1) % 3 }
            }

            // Copy track pill
            Rectangle {
                width: cpTxt.implicitWidth + 16; height: 24; radius: 12
                color: root.copied ? root.accent : (cpm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                Text {
                    id: cpTxt
                    anchors.centerIn: parent
                    text: root.copied ? "\uF00C Copied" : "\uF0C5 Copy"
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    color: root.copied ? Qt.darker(root.accent, 3.2) : root.textDim
                }
                MouseArea { id: cpm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.copyTrack() }
            }

            // Collapse button
            Rectangle {
                width: 24; height: 24; radius: 12
                color: clm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                Text { anchors.centerIn: parent; text: "\uF066"; font.family: Theme.fontFamily; font.pixelSize: 10; color: root.textDim }
                MouseArea { id: clm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.collapseRequested() }
            }
        }

        // ── Hero Row: Spinning Vinyl + Animated Tonearm + Track Info + Visualizer ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 20

            // Vinyl + Tonearm container
            Item {
                width: 142
                height: 134

                // Bass-reactive glowing aura
                Rectangle {
                    anchors.centerIn: vinylDisc
                    width: 126 + 22 * root.bass
                    height: width
                    radius: width / 2
                    color: root.accent
                    opacity: root.isPlaying ? (0.38 + 0.4 * root.bass) : 0.16
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 42; autoPaddingEnabled: true }
                }

                // Spinning Vinyl Disc
                ClippingRectangle {
                    id: vinylDisc
                    x: 2; y: 2
                    width: 130; height: 130
                    radius: 65
                    color: "#0e0e12"
                    border.width: 2
                    border.color: Qt.rgba(1, 1, 1, 0.2)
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
                        font.family: Theme.fontFamily; font.pixelSize: 36; color: root.textDim
                    }

                    // Subtle vinyl groove rings
                    Repeater {
                        model: [112, 92, 72]
                        Rectangle {
                            required property int modelData
                            anchors.centerIn: parent
                            width: modelData; height: modelData; radius: modelData / 2
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.1)
                        }
                    }

                    // Center metallic label & spindle hole
                    Rectangle {
                        anchors.centerIn: parent
                        width: 28; height: 28; radius: 14
                        color: Qt.alpha(root.accent, 0.85)
                        border.width: 2; border.color: Qt.rgba(1, 1, 1, 0.35)
                        Rectangle {
                            anchors.centerIn: parent
                            width: 10; height: 10; radius: 5
                            color: "#0b0b0e"
                        }
                    }
                }

                // Animated Tonearm Stylus (swings onto record when playing!)
                Item {
                    x: 124; y: 4
                    width: 16; height: 80
                    transformOrigin: Item.Top
                    rotation: root.isPlaying ? 26 : 4
                    Behavior on rotation { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                    // Pivot base
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 14; height: 14; radius: 7
                        color: Qt.rgba(1, 1, 1, 0.85)
                        border.width: 2; border.color: root.accent
                    }
                    // Arm rod
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 12; width: 3; height: 54; radius: 1.5
                        color: Qt.rgba(1, 1, 1, 0.78)
                    }
                    // Cartridge head
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 62; width: 8; height: 12; radius: 3
                        color: root.accentLight
                    }
                }
            }

            // Track Info + 3-Mode Live Visualizer
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: root.media?.active ? root.media.title : "Nothing playing"
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    color: root.textCol
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: (root.media?.artist || "Unknown artist") + (root.media?.player?.trackAlbum ? ("  ·  " + root.media.player.trackAlbum) : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: root.textDim
                    elide: Text.ElideRight
                }

                // 3-mode Interactive Visualizer Box (click to cycle mode!)
                Rectangle {
                    Layout.fillWidth: true
                    height: 76
                    radius: 14
                    color: Qt.rgba(0, 0, 0, 0.28)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.1)
                    clip: true

                    // MODE 0: Gradient Spectrum Bars + Gravity Peak-Hold Caps
                    Row {
                        visible: root.vizMode === 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        spacing: 5
                        height: parent.height - 16

                        Repeater {
                            model: 32
                            Item {
                                required property int index
                                readonly property real amp: root.bars[index] ?? 0
                                readonly property real pk: root.peaks[index] ?? 0
                                width: 9; height: parent.height

                                // Main gradient bar
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: Math.max(4, Math.round(parent.height * amp))
                                    radius: 4
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: root.accentLight }
                                        GradientStop { position: 0.5; color: root.accent }
                                        GradientStop { position: 1.0; color: Qt.alpha(root.accentAlt, 0.55) }
                                    }
                                    Behavior on height { NumberAnimation { duration: 18; easing.type: Easing.OutQuad } }
                                }

                                // Floating glowing peak-hold cap
                                Rectangle {
                                    visible: pk > 0.06
                                    width: parent.width; height: 3; radius: 1.5
                                    y: Math.max(0, parent.height - Math.round(parent.height * pk) - 5)
                                    color: "#ffffff"
                                    opacity: 0.85
                                }
                            }
                        }
                    }

                    // MODE 1: Symmetric Mirror Wave
                    Row {
                        visible: root.vizMode === 1
                        anchors.centerIn: parent
                        spacing: 5
                        height: parent.height - 12

                        Repeater {
                            model: 32
                            Rectangle {
                                required property int index
                                readonly property real amp: root.bars[index] ?? 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 9
                                height: Math.max(6, Math.round(parent.height * amp))
                                radius: 4.5
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: root.accentLight }
                                    GradientStop { position: 0.5; color: root.accent }
                                    GradientStop { position: 1.0; color: root.accentLight }
                                }
                                opacity: 0.45 + 0.55 * amp
                                Behavior on height { NumberAnimation { duration: 18; easing.type: Easing.OutQuad } }
                            }
                        }
                    }

                    // MODE 2: Floating Glow Dots
                    Row {
                        visible: root.vizMode === 2
                        anchors.centerIn: parent
                        spacing: 5
                        height: parent.height - 14

                        Repeater {
                            model: 32
                            Item {
                                required property int index
                                readonly property real amp: root.bars[index] ?? 0
                                width: 9; height: parent.height
                                Rectangle {
                                    width: 9; height: 9; radius: 4.5
                                    y: Math.max(0, parent.height - 9 - Math.round((parent.height - 9) * amp))
                                    color: amp > 0.65 ? "#ffffff" : root.accentLight
                                    Behavior on y { NumberAnimation { duration: 20; easing.type: Easing.OutQuad } }
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 3
                                    height: Math.max(2, Math.round((parent.height - 12) * amp))
                                    radius: 1.5
                                    color: Qt.alpha(root.accent, 0.35)
                                    Behavior on height { NumberAnimation { duration: 20 } }
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.vizMode = (root.vizMode + 1) % 3
                    }
                }
            }
        }

        // ── Glowing Seek Slider with Hover Timestamp ──
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Item {
                id: seekTrack
                Layout.fillWidth: true
                height: 22
                readonly property real frac: root.media ? root.media.progress : 0

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 7; radius: 3.5
                    color: Qt.rgba(1, 1, 1, 0.14)
                    Rectangle {
                        width: parent.width * seekTrack.frac
                        height: parent.height; radius: 3.5
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.alpha(root.accent, 0.55) }
                            GradientStop { position: 1; color: root.accentLight }
                        }
                    }
                }

                Rectangle {
                    width: 16; height: 16; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * seekTrack.frac - width / 2))
                    color: "#ffffff"
                    scale: seekMouse.pressed ? 1.25 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.accent; shadowBlur: 0.9; shadowOpacity: 0.85; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                }

                MouseArea {
                    id: seekMouse
                    anchors.fill: parent
                    hoverEnabled: true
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
                Text {
                    visible: seekMouse.containsMouse && (root.media?.length ?? 0) > 0
                    text: root.media ? root.media.clock((seekMouse.mouseX / Math.max(1, seekTrack.width)) * root.media.length) : ""
                    font.family: Theme.fontFamily; font.pixelSize: 10; color: root.accentLight
                }
                Item { Layout.fillWidth: true }
                Text { text: root.media ? root.media.clock(root.media.length) : "0:00"; font.family: Theme.fontFamily; font.pixelSize: 10; color: root.textDim }
            }
        }

        // ── Transport Deck: Shuffle, Prev, -10s, Play/Pause, +10s, Next, Loop ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Row {
                spacing: 8
                component CtrlBtn: Rectangle {
                    property string glyph: ""
                    property string label: ""
                    property bool primary: false
                    property bool lit: false
                    signal clicked()
                    width: primary ? 46 : (label !== "" ? 38 : 34)
                    height: primary ? 46 : 34
                    radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: primary ? root.accent : lit ? Qt.alpha(root.accent, 0.28) : (bm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                    border.width: lit ? 1 : 0
                    border.color: root.accent
                    scale: bm.pressed ? 0.92 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }
                    layer.enabled: primary
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.accent; shadowBlur: 0.8; shadowOpacity: 0.6; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                    Text {
                        anchors.centerIn: parent
                        text: label !== "" ? label : glyph
                        font.family: Theme.fontFamily
                        font.pixelSize: primary ? 16 : (label !== "" ? 10 : 12)
                        font.weight: (primary || label !== "") ? Font.DemiBold : Font.Normal
                        color: primary ? Qt.darker(root.accent, 3.2) : lit ? root.accentLight : root.textCol
                    }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
                }

                CtrlBtn {
                    glyph: "\uF074"
                    lit: root.media?.player?.shuffle ?? false
                    onClicked: if (root.media?.player && root.media.player.shuffleSupported) root.media.player.shuffle = !root.media.player.shuffle
                }
                CtrlBtn { glyph: "\uF048"; onClicked: if (root.media) root.media.prev() }
                CtrlBtn { label: "-10"; onClicked: if (root.media) root.media.seekBy(-10) }
                CtrlBtn { glyph: root.isPlaying ? "\uF04C" : "\uF04B"; primary: true; onClicked: if (root.media) root.media.toggle() }
                CtrlBtn { label: "+10"; onClicked: if (root.media) root.media.seekBy(10) }
                CtrlBtn { glyph: "\uF051"; onClicked: if (root.media) root.media.next() }
                CtrlBtn {
                    glyph: (root.media?.player?.loopState === MprisLoopState.Track) ? "\uF01E" : "\uF079"
                    lit: (root.media?.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                    onClicked: root.cycleLoop()
                }
            }

            Item { Layout.fillWidth: true }

            // Inline Glowing Volume Slider (0% - 150%) + Mute
            RowLayout {
                Layout.preferredWidth: 210
                spacing: 8

                Rectangle {
                    width: 28; height: 28; radius: 14
                    color: root.muted ? Qt.alpha(Theme.colors.crit, 0.35) : Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        anchors.centerIn: parent
                        text: root.muted || root.volume === 0 ? "\uF026" : root.volume < 50 ? "\uF027" : "\uF028"
                        font.family: Theme.fontFamily; font.pixelSize: 11
                        color: root.muted ? Theme.colors.crit : root.textCol
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.muteToggled() }
                }

                Item {
                    id: volTrack
                    Layout.fillWidth: true
                    height: 18
                    readonly property real frac: Math.max(0, Math.min(1, root.volume / 150.0))

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width; height: 5; radius: 2.5
                        color: Qt.rgba(1, 1, 1, 0.14)
                        Rectangle {
                            width: parent.width * volTrack.frac
                            height: parent.height; radius: 2.5
                            color: root.volume > 100 ? Theme.colors.warn : root.accent
                        }
                    }
                    Rectangle {
                        width: 12; height: 12; radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * volTrack.frac - width / 2))
                        color: "#ffffff"
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        function setV(mx) { root.volumeChangedByUser(Math.max(0, Math.min(1.5, (mx / Math.max(1, width)) * 1.5))) }
                        onPressed: m => setV(m.x)
                        onPositionChanged: m => { if (pressed) setV(m.x) }
                    }
                }

                Text {
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                    text: root.volume + "%"
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    color: root.volume > 100 ? Theme.colors.warn : root.textDim
                }
            }
        }

        // ── Bottom Strip: Playback Speed Pills + Volume Boost Preset ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text { text: "SPEED"; font.family: Theme.fontFamily; font.pixelSize: 9; font.letterSpacing: 1.0; color: root.textDim }

            Repeater {
                model: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                Rectangle {
                    required property real modelData
                    readonly property bool on: Math.abs(root.playbackRate - modelData) < 0.05
                    width: 44; height: 24; radius: 12
                    color: on ? root.accent : (rm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                    Text {
                        anchors.centerIn: parent
                        text: modelData + "×"
                        font.family: Theme.fontFamily; font.pixelSize: 10
                        font.weight: on ? Font.DemiBold : Font.Normal
                        color: on ? Qt.darker(root.accent, 3.2) : root.textDim
                    }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setRate(modelData) }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: 82; height: 24; radius: 12
                color: root.volume > 100 ? Theme.colors.warn : Qt.rgba(1, 1, 1, 0.07)
                Text {
                    anchors.centerIn: parent
                    text: root.volume > 100 ? "\uF0E7 Boosted" : "\uF0E7 150% Boost"
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    font.weight: root.volume > 100 ? Font.DemiBold : Font.Normal
                    color: root.volume > 100 ? "#111111" : root.textDim
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.volumeChangedByUser(root.volume > 100 ? 1.0 : 1.5) }
            }
        }
    }
}
