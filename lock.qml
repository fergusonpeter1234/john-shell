//@ pragma Env QSG_RENDER_LOOP=threaded

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// Riced Wayland lockscreen (WlSessionLock + PAM) for quickshell-lite.
// Runs on-demand as its own process (0 MB idle RAM when unlocked).
// Features a live clock, frosted glass password pill with shake-on-error,
// and an automatic spinning-vinyl + tonearm + 60fps cava visualizer deck when music is playing.
ShellRoot {
    id: root

    Component.onCompleted: Quickshell.watchFiles = false

    readonly property int testUnlockAfter: parseInt(Quickshell.env("LOCK_TEST_UNLOCK_AFTER") ?? "") || 0
    readonly property string userName: Quickshell.env("USER") || "user"

    property string password: ""
    property bool checking: false
    property bool leaving: false
    property string errorMsg: ""
    property int failPulse: 0
    property date now: new Date()
    property string wallThumb: ""

    // Live theme colors
    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#61619f")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.5), Math.max(baseCol.hslLightness, 0.64), 1)
    readonly property color accentDeep: Qt.hsla(accent.hslHue, accent.hslSaturation, accent.hslLightness * 0.68, 1)
    readonly property color fg: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color fgDim: Qt.rgba(fg.r, fg.g, fg.b, 0.62)
    readonly property color bgTint: Qt.color(Theme.colors.bg ?? "#101010")
    readonly property color crit: Qt.color(Theme.colors.crit ?? "#ff5566")

    MediaState { id: media }

    // On-demand 60fps cava equalizer (runs ONLY while music is playing on lockscreen)
    property var eqLevels: new Array(24).fill(0)
    property real bassLevel: 0

    Process {
        id: cavaProc
        running: media.active && media.playing && !root.leaving
        command: [
            "sh", "-c",
            "TMP=$(mktemp /tmp/qs-lock-cava.XXXXXX); " +
            "printf '[general]\\nframerate = 60\\nbars = 24\\nautosens = 1\\n[input]\\nmethod = pipewire\\nsource = auto\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 100\\nbar_delimiter = 59\\n[smoothing]\\nnoise_reduction = 20\\nmonstercat = 0\\nwaves = 0\\n' > \"$TMP\"; " +
            "trap 'rm -f \"$TMP\"' EXIT; exec cava -p \"$TMP\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const raw = line.split(";").slice(0, 24)
                if (raw.length < 4) return
                const arr = []
                let bass = 0
                for (let i = 0; i < 24; i++) {
                    const v = Math.min(1, (parseInt(raw[i]) || 0) / 100)
                    arr.push(v)
                    if (i < 4) bass += v
                }
                root.eqLevels = arr
                root.bassLevel = bass / 4
            }
        }
        onRunningChanged: {
            if (!running) {
                root.eqLevels = new Array(24).fill(0)
                root.bassLevel = 0
            }
        }
    }

    // Grab current wallpaper path (and extract a frame if it's a video) for the blurred lock backdrop
    Process {
        id: wallResolve
        running: true
        command: [
            "sh", "-c",
            "W=$(cat \"$HOME/.cache/quickshell-lite/wallpaper\" 2>/dev/null | head -n 1); " +
            "[ -f \"$W\" ] || exit 0; " +
            "case \"$(printf '%s' \"$W\" | tr '[:upper:]' '[:lower:]')\" in " +
            "  *.mp4|*.webm|*.mkv|*.mov|*.gif) " +
            "    OUT=\"$HOME/.cache/quickshell-lite/lock-bg.jpg\"; " +
            "    ffmpeg -nostdin -loglevel error -y -ss 1 -i \"$W\" -frames:v 1 -vf scale=1280:-2 \"$OUT\" 2>/dev/null || true; " +
            "    [ -s \"$OUT\" ] && printf '%s\\n' \"$OUT\" ;; " +
            "  *) printf '%s\\n' \"$W\" ;; " +
            "esac"
        ]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => wallResolve.buf += d }
        onExited: {
            const p = buf.trim()
            if (p) root.wallThumb = "file://" + p
        }
    }

    Timer {
        interval: 1000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    function submit() {
        if (password === "" || checking || leaving) return
        checking = true
        errorMsg = ""
        if (!pam.start()) reject("PAM failed to start")
    }

    function reject(msg) {
        if (!checking) return
        checking = false
        password = ""
        errorMsg = msg || "Wrong password"
        failPulse += 1
    }

    PamContext {
        id: pam
        config: "login"

        onPamMessage: {
            if (responseRequired) respond(root.password)
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.checking = false
                root.password = ""
                root.errorMsg = ""
                root.leaving = true
                unlockTimer.start()
            } else {
                root.reject("Wrong password")
            }
        }
        onError: root.reject("Authentication error")
    }

    Timer {
        id: pamTimeout
        interval: 30000
        running: root.checking
        onTriggered: {
            pam.abort()
            root.reject("Timed out")
        }
    }

    Timer {
        id: unlockTimer
        interval: 320
        onTriggered: {
            sessionLock.locked = false
            quitTimer.start()
        }
    }
    Timer { id: quitTimer; interval: 150; onTriggered: Qt.quit() }

    Timer {
        interval: testUnlockAfter * 1000
        running: testUnlockAfter > 0
        onTriggered: {
            root.leaving = true
            unlockTimer.start()
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: true
        onSecureChanged: if (!secure && !root.leaving) Qt.exit(1)

        WlSessionLockSurface {
            color: "#090a0f"

            Item {
                id: surface
                anchors.fill: parent
                focus: true

                Spring { id: appear; omega: 14; zeta: 0.85; target: root.leaving ? 0 : 1 }
                Component.onCompleted: {
                    appear.value = 0
                    surface.forceActiveFocus()
                }

                // Keyboard capture anywhere on screen
                Keys.onPressed: event => {
                    if (root.checking || root.leaving) { event.accepted = true; return }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.submit()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Backspace) {
                        if (root.password.length > 0) root.password = root.password.slice(0, -1)
                        root.errorMsg = ""
                        event.accepted = true
                    } else if (event.key === Qt.Key_Escape) {
                        root.password = ""
                        root.errorMsg = ""
                        event.accepted = true
                    } else if (event.text && event.text.length > 0 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        const code = event.text.charCodeAt(0)
                        if (code >= 32 && code !== 127) {
                            root.password += event.text
                            root.errorMsg = ""
                            event.accepted = true
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: surface.forceActiveFocus()
                }

                // ── Blurred Wallpaper Backdrop ──
                Image {
                    id: bgImg
                    anchors.fill: parent
                    source: root.wallThumb
                    fillMode: Image.PreserveAspectCrop
                    visible: source !== "" && status === Image.Ready
                    scale: 1.06 + (1 - appear.value) * 0.04
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 52
                        saturation: 0.25
                    }
                }

                // Smoked theme-tinted scrim
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(root.bgTint.r * 0.35, root.bgTint.g * 0.35, root.bgTint.b * 0.35, 0.58) }
                        GradientStop { position: 0.5; color: Qt.rgba(root.bgTint.r * 0.25, root.bgTint.g * 0.25, root.bgTint.b * 0.25, 0.68) }
                        GradientStop { position: 1.0; color: Qt.rgba(root.bgTint.r * 0.20, root.bgTint.g * 0.20, root.bgTint.b * 0.20, 0.80) }
                    }
                }

                // Subtle ambient glow behind center
                Rectangle {
                    anchors.centerIn: parent
                    width: 620
                    height: 620
                    radius: 310
                    color: root.accent
                    opacity: (media.active ? 0.14 + root.bassLevel * 0.14 : 0.09) * appear.value
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 64 }
                }

                // ── Main Content Stack ──
                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 80, 560)
                    spacing: media.active ? 28 : 42
                    opacity: Math.max(0, Math.min(1, appear.value))
                    scale: 0.94 + 0.06 * appear.value

                    // ── Clock & Date ──
                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 4

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Config.clock24h
                                ? Qt.formatDateTime(root.now, "HH:mm")
                                : (root.now.getHours() % 12 || 12) + ":" + Qt.formatDateTime(root.now, "mm")
                            font.family: Theme.fontFamily
                            font.pixelSize: media.active ? 74 : 96
                            font.weight: Font.Bold
                            color: root.fg
                            Behavior on font.pixelSize { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                shadowEnabled: true
                                shadowColor: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.45)
                                shadowBlur: 0.85
                                shadowHorizontalOffset: 0
                                shadowVerticalOffset: 0
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Qt.formatDateTime(root.now, "dddd, MMMM d") + (Config.clock24h ? "" : (" · " + Qt.formatDateTime(root.now, "AP")))
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                            font.weight: Font.Medium
                            color: root.fgDim
                        }
                    }

                    // ── Riced Vinyl Media Deck (shown whenever music is active) ──
                    Rectangle {
                        id: mediaCard
                        visible: media.active && media.title !== ""
                        Layout.fillWidth: true
                        implicitHeight: mediaCol.implicitHeight + 32
                        radius: 26
                        color: Qt.rgba(root.bgTint.r * 0.4, root.bgTint.g * 0.4, root.bgTint.b * 0.4, 0.56)
                        border.width: 1
                        border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.34)
                        clip: true

                        // Subtle blurred album-art glow inside card
                        Image {
                            anchors.fill: parent
                            source: media.art
                            fillMode: Image.PreserveAspectCrop
                            visible: source !== "" && status === Image.Ready
                            opacity: 0.24
                            layer.enabled: true
                            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 44 }
                        }

                        ColumnLayout {
                            id: mediaCol
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 14

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 18

                                // ── Spinning Vinyl Disc + Animated Tonearm ──
                                Item {
                                    id: vinylBox
                                    Layout.preferredWidth: 122
                                    Layout.preferredHeight: 122

                                    // Bass-reactive accent halo
                                    Rectangle {
                                        anchors.centerIn: vinylDisc
                                        width: vinylDisc.width + 12 + root.bassLevel * 18
                                        height: width
                                        radius: width / 2
                                        color: root.accent
                                        opacity: media.playing ? (0.28 + root.bassLevel * 0.42) : 0.14
                                        Behavior on width { NumberAnimation { duration: 75 } }
                                        Behavior on opacity { NumberAnimation { duration: 90 } }
                                        layer.enabled: true
                                        layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 24 }
                                    }

                                    // Vinyl disc
                                    Item {
                                        id: vinylDisc
                                        width: 112
                                        height: 112
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left

                                        property real spinAngle: 0
                                        NumberAnimation on spinAngle {
                                            from: 0; to: 360; duration: 7500; loops: Animation.Infinite
                                            running: media.active && media.playing && !root.leaving
                                        }
                                        rotation: spinAngle

                                        // Outer black vinyl with subtle grooves
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: width / 2
                                            color: "#111218"
                                            border.width: 1.5
                                            border.color: Qt.rgba(1, 1, 1, 0.16)
                                        }
                                        Repeater {
                                            model: [98, 86, 74, 62]
                                            Rectangle {
                                                required property int modelData
                                                anchors.centerIn: parent
                                                width: modelData; height: modelData; radius: modelData / 2
                                                color: "transparent"
                                                border.width: 1
                                                border.color: Qt.rgba(1, 1, 1, 0.055)
                                            }
                                        }
                                        // Specular vinyl sheen
                                        Rectangle {
                                            anchors.fill: parent; radius: width / 2
                                            rotation: 45
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.12) }
                                                GradientStop { position: 0.45; color: "transparent" }
                                                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.06) }
                                                GradientStop { position: 1.0; color: "transparent" }
                                            }
                                        }

                                        // Center album art label (circular clipped)
                                        Item {
                                            anchors.centerIn: parent
                                            width: 56; height: 56
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                maskEnabled: true
                                                maskSource: labelMask
                                            }
                                            Rectangle {
                                                anchors.fill: parent
                                                color: root.accentDeep
                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: artImg.status !== Image.Ready
                                                    text: "\uF001"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 20
                                                    color: root.fg
                                                }
                                            }
                                            Image {
                                                id: artImg
                                                anchors.fill: parent
                                                source: media.art
                                                sourceSize.width: 128
                                                sourceSize.height: 128
                                                fillMode: Image.PreserveAspectCrop
                                                smooth: true
                                            }
                                        }
                                        Item {
                                            id: labelMask
                                            width: 56; height: 56
                                            visible: false
                                            layer.enabled: true
                                            Rectangle { anchors.fill: parent; radius: 28; color: "white" }
                                        }

                                        // Center spindle hole
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 10; height: 10; radius: 5
                                            color: "#0b0c10"
                                            border.width: 1.5
                                            border.color: Qt.rgba(1, 1, 1, 0.45)
                                        }
                                    }

                                    // Animated Tonearm Stylus
                                    Item {
                                        width: 24; height: 76
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.topMargin: 6
                                        transformOrigin: Item.Top
                                        rotation: media.playing ? 22 : 4
                                        Behavior on rotation { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }

                                        // Pivot base
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 0; width: 14; height: 14; radius: 7
                                            color: "#2b2e3a"
                                            border.width: 1.5; border.color: root.accent
                                        }
                                        // Arm shaft
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 12; width: 3; height: 48; radius: 1.5
                                            color: Qt.rgba(1, 1, 1, 0.78)
                                        }
                                        // Cartridge head
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 56; width: 8; height: 13; radius: 2
                                            color: root.accent
                                        }
                                    }
                                }

                                // ── Track Info, Equalizer & Transport Controls ──
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: media.title
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 16
                                            font.weight: Font.Bold
                                            color: root.fg
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            visible: media.artist !== ""
                                            text: media.artist
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            color: root.fgDim
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // 24-bar glowing 60fps equalizer
                                    Row {
                                        Layout.fillWidth: true
                                        height: 26
                                        spacing: 3
                                        Repeater {
                                            model: 24
                                            Item {
                                                required property int index
                                                width: Math.max(4, (parent.width - 23 * 3) / 24)
                                                height: parent.height
                                                readonly property real lvl: root.eqLevels[index] ?? 0
                                                Rectangle {
                                                    anchors.bottom: parent.bottom
                                                    width: parent.width
                                                    height: Math.max(3, Math.round(parent.height * Math.pow(parent.lvl, 0.85)))
                                                    radius: width / 2
                                                    color: root.accent
                                                    opacity: 0.45 + 0.55 * parent.lvl
                                                    Behavior on height { NumberAnimation { duration: 22 } }
                                                }
                                            }
                                        }
                                    }

                                    // Transport controls (Prev / Play-Pause / Next)
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 12

                                        Repeater {
                                            model: [
                                                { glyph: "\uF048", primary: false, act: "prev" },
                                                { glyph: media.playing ? "\uF04C" : "\uF04B", primary: true, act: "toggle" },
                                                { glyph: "\uF051", primary: false, act: "next" }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                width: modelData.primary ? 40 : 32
                                                height: width
                                                radius: width / 2
                                                color: modelData.primary
                                                    ? root.accent
                                                    : (bm.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                                                scale: bm.pressed ? 0.84 : bm.containsMouse ? 1.14 : 1.0
                                                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.6 } }
                                                Behavior on color { ColorAnimation { duration: 140 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.glyph
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: modelData.primary ? 15 : 12
                                                    color: modelData.primary ? Qt.darker(root.accent, 3.2) : root.fg
                                                }

                                                MouseArea {
                                                    id: bm
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (modelData.act === "prev") media.prev()
                                                        else if (modelData.act === "next") media.next()
                                                        else media.toggle()
                                                        surface.forceActiveFocus()
                                                    }
                                                }
                                            }
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            text: media.clock(media.position) + " / " + media.clock(media.length)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            color: root.fgDim
                                        }
                                    }
                                }
                            }

                            // Interactive glowing seek bar
                            Item {
                                Layout.fillWidth: true
                                height: 14
                                visible: media.length > 0

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width; height: 4; radius: 2
                                    color: Qt.rgba(1, 1, 1, 0.14)
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(4, parent.width * media.progress)
                                    height: 4; radius: 2
                                    color: root.accent
                                    Behavior on width { enabled: !seekMouse.pressed; NumberAnimation { duration: 200 } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 10 }
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(4, parent.width * media.progress)
                                    height: 4; radius: 2
                                    color: root.accent
                                    Behavior on width { enabled: !seekMouse.pressed; NumberAnimation { duration: 200 } }
                                }
                                MouseArea {
                                    id: seekMouse
                                    anchors.fill: parent
                                    cursorShape: media.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: media.canSeek
                                    onPressed: m => { media.seekTo(Math.max(0, Math.min(1, m.x / Math.max(1, width)))); surface.forceActiveFocus() }
                                    onPositionChanged: m => { if (pressed) media.seekTo(Math.max(0, Math.min(1, m.x / Math.max(1, width)))) }
                                }
                            }
                        }
                    }

                    // ── Frosted Password Pill ──
                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 10

                        // User chip
                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8
                            Text {
                                text: Distro.glyph
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                color: root.accent
                            }
                            Text {
                                text: root.userName
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: root.fgDim
                            }
                        }

                        // Password input pill with shake on wrong password
                        Item {
                            id: passWrap
                            Layout.alignment: Qt.AlignHCenter
                            width: 300
                            height: 48

                            property real shakeX: 0
                            transform: Translate { x: passWrap.shakeX }

                            Connections {
                                target: root
                                function onFailPulseChanged() { shakeAnim.restart() }
                            }

                            SequentialAnimation {
                                id: shakeAnim
                                NumberAnimation { target: passWrap; property: "shakeX"; to: -12; duration: 45 }
                                NumberAnimation { target: passWrap; property: "shakeX"; to: 12; duration: 55 }
                                NumberAnimation { target: passWrap; property: "shakeX"; to: -8; duration: 50 }
                                NumberAnimation { target: passWrap; property: "shakeX"; to: 6; duration: 45 }
                                NumberAnimation { target: passWrap; property: "shakeX"; to: 0; duration: 45 }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 24
                                color: Qt.rgba(root.bgTint.r * 0.4, root.bgTint.g * 0.4, root.bgTint.b * 0.4, 0.62)
                                border.width: 1.5
                                border.color: root.errorMsg !== ""
                                    ? root.crit
                                    : root.checking
                                      ? root.accent
                                      : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, root.password.length > 0 ? 0.85 : 0.35)
                                Behavior on border.color { ColorAnimation { duration: 180 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Text {
                                        text: root.checking ? "\uF110" : String.fromCodePoint(0xF033E)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 15
                                        color: root.errorMsg !== "" ? root.crit : root.accent
                                        RotationAnimation on rotation {
                                            from: 0; to: 360; duration: 900; loops: Animation.Infinite
                                            running: root.checking
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.checking
                                            ? "Unlocking…"
                                            : root.password.length > 0
                                              ? "•".repeat(Math.min(28, root.password.length))
                                              : "Enter password…"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: root.password.length > 0 ? 18 : 13
                                        font.letterSpacing: root.password.length > 0 ? 2 : 0
                                        color: root.password.length > 0 ? root.fg : root.fgDim
                                        elide: Text.ElideLeft
                                    }

                                    Rectangle {
                                        width: 30; height: 30; radius: 15
                                        color: root.password.length > 0 ? root.accent : Qt.rgba(1, 1, 1, 0.08)
                                        scale: subM.pressed ? 0.86 : subM.containsMouse ? 1.1 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                                        Behavior on color { ColorAnimation { duration: 160 } }
                                        Text {
                                            anchors.centerIn: parent
                                            text: "\uF061"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            color: root.password.length > 0 ? Qt.darker(root.accent, 3.2) : root.fgDim
                                        }
                                        MouseArea {
                                            id: subM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.submit()
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            height: 16
                            text: root.errorMsg
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: root.crit
                            opacity: root.errorMsg !== "" ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }
                }
            }
        }
    }
}
