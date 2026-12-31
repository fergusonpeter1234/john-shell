import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Maxed-out cinematic power animation overlay for Power off, Restart, and Log out.
// Supports 3 styles (Config.powerAnimation):
//   - "vortex": Interstellar-style black hole (shockwave pulse, gravitational anticipation swell,
//               28 orbiting star/matter streams, dual counter-rotating photon rings, tilted accretion
//               disc, chromatic ghost trail, full-screen spiral implosion, anamorphic star-flash)
//   - "crt":    Retro CRT tube collapse (vertical squash to horizontal scanline -> phosphor dot flash)
//   - "fade":   Cinematic vignette & smooth fade-to-black
//   - "off":    Instant execution
// Includes an Esc-to-cancel grace window during the initial buildup phase.
PanelWindow {
    id: vortex

    property string action: ""          // "poweroff", "reboot", "logout", or "preview"
    property string style: Config.powerAnimation
    property bool active: false
    property bool canceling: false
    property real progress: 0.0         // 0 -> 1 main animation
    property real shock: 0.0            // 0 -> 1 initial outward shockwave pulse
    property real spark: 0.0            // 0 -> 1 -> 0 final singularity / phosphor flash

    signal finished()

    readonly property real speed: Math.max(0.5, Math.min(2.0, Config.powerAnimSpeed || 1.0))
    readonly property bool canCancel: active && !canceling && progress < 0.30
    readonly property real diag: Math.hypot(width, height)

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color actionHueCol: action === "poweroff"
        ? Qt.color(Theme.colors.crit ?? "#ff5566")
        : action === "logout"
          ? Qt.hsla((baseCol.hslHue + 0.14) % 1.0, 0.72, 0.65, 1)
          : Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.72), Math.max(baseCol.hslLightness, 0.65), 1)
    readonly property color accent: actionHueCol
    readonly property color accentAlt: Qt.hsla((accent.hslHue + 0.12) % 1.0, Math.min(1, accent.hslSaturation + 0.1), 0.72, 1)

    readonly property string statusText: action === "poweroff" ? "Shutting down…"
        : action === "reboot" ? "Restarting…"
        : action === "logout" ? "Logging out…"
        : "Power Animation Preview"
    readonly property string statusGlyph: action === "poweroff" ? String.fromCodePoint(0xF0425)
        : action === "reboot" ? String.fromCodePoint(0xF0709)
        : action === "logout" ? String.fromCodePoint(0xF0343)
        : Distro.glyph

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-lite-vortex"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    color: "#000000"
    visible: active

    function trigger(act, overrideStyle) {
        action = act || "preview"
        style = overrideStyle || Config.powerAnimation || "vortex"
        if (style === "off") {
            executeAction()
            return
        }
        canceling = false
        progress = 0.0
        shock = 0.0
        spark = 0.0
        active = true
        keyTrap.forceActiveFocus()
        seq.restart()
    }

    function cancelNow() {
        if (!canCancel) return
        canceling = true
        seq.stop()
        cancelAnim.restart()
    }

    function executeAction() {
        if (action === "poweroff" || action === "reboot") {
            Quickshell.execDetached([
                "sh", "-c",
                '[ -d /run/systemd/system ] && exec systemctl "$1"; exec loginctl "$1"',
                "power", action
            ])
        } else if (action === "logout") {
            Compositor.logout()
            active = false
            finished()
        } else {
            active = false
            finished()
        }
    }

    // Keyboard & click-to-cancel during grace window
    Item {
        id: keyTrap
        anchors.fill: parent
        focus: vortex.active
        Keys.onEscapePressed: vortex.cancelNow()
    }

    SequentialAnimation {
        id: cancelAnim
        ParallelAnimation {
            NumberAnimation { target: vortex; property: "progress"; to: 0.0; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: vortex; property: "shock"; to: 0.0; duration: 200; easing.type: Easing.OutCubic }
        }
        ScriptAction {
            script: {
                vortex.active = false
                vortex.canceling = false
                vortex.finished()
            }
        }
    }

    SequentialAnimation {
        id: seq

        // Hold 1 frame so ScreencopyView captures the live desktop cleanly
        PauseAnimation { duration: 40 }

        // Outward gravitational shockwave + buildup + main implosion
        ParallelAnimation {
            NumberAnimation {
                target: vortex
                property: "shock"
                from: 0.0; to: 1.0
                duration: Math.round(520 / vortex.speed)
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: vortex
                property: "progress"
                from: 0.0; to: 1.0
                duration: Math.round((vortex.style === "crt" ? 760 : vortex.style === "fade" ? 680 : 1220) / vortex.speed)
                easing.type: vortex.style === "vortex" ? Easing.InOutQuart : Easing.InCubic
            }
        }

        // Singularity / CRT phosphor star-flash
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 0.0; to: 1.0
            duration: Math.round((vortex.style === "fade" ? 1 : 95) / vortex.speed)
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 1.0; to: 0.0
            duration: Math.round((vortex.style === "fade" ? 1 : 220) / vortex.speed)
            easing.type: Easing.InCubic
        }

        PauseAnimation { duration: 90 }
        ScriptAction { script: vortex.executeAction() }
    }

    // Pure pitch-black space void
    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // ── STYLE 1: MAXED-OUT GARGANTUA / INTERSTELLAR BLACK HOLE VORTEX ──
    Item {
        id: vortexStage
        anchors.fill: parent
        visible: vortex.style === "vortex"

        // Gravitational anticipation: slight outward swell (0..0.18), then violent spiral implosion into 0
        readonly property real implodeT: Math.max(0.0, (vortex.progress - 0.13) / 0.87)
        readonly property real swell: Math.sin(Math.min(1.0, vortex.progress / 0.22) * Math.PI) * 0.045
        // Visceral gravitational micro-shake peaking right before horizon crossing
        readonly property real shakeAmp: Math.sin(Math.min(1.0, implodeT / 0.88) * Math.PI) * 9.0 * (1.0 - implodeT * 0.35)
        readonly property real shakeX: Math.sin(vortex.progress * 97.0) * shakeAmp
        readonly property real shakeY: Math.cos(vortex.progress * 113.0) * shakeAmp

        transform: Translate { x: vortexStage.shakeX; y: vortexStage.shakeY }

        // Deep-space swirling cosmic nebula clouds behind the collapsing screen
        Item {
            anchors.centerIn: parent
            width: vortex.diag * 0.9
            height: width
            rotation: vortex.progress * 140
            scale: 0.4 + Math.sin(Math.min(1, vortex.progress / 0.92) * Math.PI) * 0.75
            opacity: Math.sin(Math.min(1, vortex.progress / 0.95) * Math.PI) * 0.45

            Rectangle {
                x: parent.width * 0.15; y: parent.height * 0.18
                width: parent.width * 0.55; height: parent.height * 0.38; radius: height / 2
                color: vortex.accent
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 64 }
            }
            Rectangle {
                x: parent.width * 0.32; y: parent.height * 0.46
                width: parent.width * 0.52; height: parent.height * 0.34; radius: height / 2
                color: vortex.accentAlt
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 64 }
            }
        }

        // Triple chromatic gravitational-lensing ghost trails lagging behind the imploding desktop
        Repeater {
            model: [
                { lag: 0.032, col: Qt.rgba(0.25, 0.92, 1.0, 0.85), alpha: 0.36, bw: 12 },
                { lag: 0.062, col: vortex.accent, alpha: 0.42, bw: 16 },
                { lag: 0.095, col: vortex.accentAlt, alpha: 0.28, bw: 20 }
            ]
            Item {
                required property var modelData
                anchors.fill: parent
                transformOrigin: Item.Center
                readonly property real gt: Math.max(0.0, vortexStage.implodeT - modelData.lag)
                scale: Math.max(0.0, (1.0 + vortexStage.swell) * (1.0 - Math.pow(gt, 1.32)))
                rotation: Math.pow(gt, 1.42) * 230
                opacity: vortex.progress > 0.16 ? Math.max(0.0, (1.0 - Math.pow(gt, 2.0)) * modelData.alpha) : 0.0

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: modelData.bw
                    border.color: modelData.col
                    radius: gt * 220
                    layer.enabled: vortex.active && parent.opacity > 0.01
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32 }
                }
            }
        }

        // Captured live desktop (windows + bar + wallpaper) twisting & imploding into the black hole
        Item {
            id: screenRig
            anchors.fill: parent
            transformOrigin: Item.Center
            scale: Math.max(0.0, (1.0 + vortexStage.swell) * (1.0 - Math.pow(vortexStage.implodeT, 1.32)))
            rotation: Math.pow(vortexStage.implodeT, 1.42) * 245
            opacity: Math.max(0.0, 1.0 - Math.pow(vortexStage.implodeT, 2.4))

            ScreencopyView {
                anchors.fill: parent
                captureSource: vortex.screen
                live: false
            }

            // Blazing chromatic edge-burn as gravity bends the desktop perimeter
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: Math.max(0, Math.sin(vortexStage.implodeT * Math.PI) * 16)
                border.color: vortex.accent
                opacity: 0.85
            }

            // Progressive gravitational darkening toward the singularity
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: vortexStage.implodeT * 0.55
            }
        }

        // Triple staggered outward gravitational-wave shockwave rings
        Repeater {
            model: [0.0, 0.14, 0.28]
            Rectangle {
                required property real modelData
                readonly property real wt: Math.max(0.0, Math.min(1.0, (vortex.shock - modelData) / Math.max(0.1, 1.0 - modelData)))
                anchors.centerIn: parent
                visible: wt > 0.01 && wt < 0.99
                width: 60 + vortex.diag * 0.95 * wt
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Math.max(1.5, 11 * (1.0 - wt))
                border.color: modelData === 0.14 ? "#ffffff" : vortex.accent
                opacity: (1.0 - wt) * (modelData === 0.14 ? 0.5 : 0.72)
                layer.enabled: visible
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.9; blurMax: 24 }
            }
        }

        // 60 hyper-speed warp stars & plasma streaks spiraling into the event horizon
        Item {
            anchors.centerIn: parent
            z: 15
            opacity: Math.min(1, vortex.progress * 3.8) * (1.0 - Math.max(0, (vortex.progress - 0.88) / 0.12))

            Repeater {
                model: 60
                Item {
                    required property int index
                    readonly property real baseAngle: (index / 60.0) * 360 + (index % 7) * 5
                    readonly property real lane: (index % 8) * 0.045
                    readonly property real st: Math.max(0, Math.min(1, (vortex.progress - lane) / (1.0 - lane)))
                    readonly property real startR: vortex.diag * (0.24 + (index % 6) * 0.075)
                    readonly property real dist: startR * Math.pow(1.0 - st, 1.65)
                    readonly property real angDeg: baseAngle + Math.pow(st, 1.25) * (420 + (index % 4) * 120)
                    readonly property real angRad: angDeg * Math.PI / 180

                    x: Math.cos(angRad) * dist
                    y: Math.sin(angRad) * dist
                    rotation: angDeg + 78

                    Rectangle {
                        anchors.centerIn: parent
                        // Streaks elongate as they accelerate into gravity well
                        width: Math.max(4, (22 + (index % 6) * 14 + Math.sin(st * Math.PI) * 38) * (1.0 - st * 0.65))
                        height: Math.max(1.5, (index % 4 === 0 ? 4.5 : 2.2) * (1.0 - st * 0.45))
                        radius: height / 2
                        color: index % 4 === 0 ? "#ffffff" : (index % 2 === 0 ? vortex.accent : vortex.accentAlt)
                        opacity: Math.sin(st * Math.PI) * 0.95
                    }
                }
            }
        }

        // Relativistic Polar Energy Jets (shoot briefly from north/south poles at peak implosion!)
        Item {
            anchors.centerIn: parent
            z: 17
            rotation: -14 + vortex.progress * 24
            readonly property real jetPeak: Math.sin(Math.max(0, Math.min(1, (vortex.progress - 0.30) / 0.58)) * Math.PI)
            opacity: jetPeak * 0.85
            visible: opacity > 0.01

            Rectangle {
                anchors.centerIn: parent
                width: 14 * parent.jetPeak
                height: vortex.height * 0.95 * parent.jetPeak
                radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.35; color: vortex.accent }
                    GradientStop { position: 0.5; color: "#ffffff" }
                    GradientStop { position: 0.65; color: vortex.accent }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                layer.enabled: parent.visible
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32; autoPaddingEnabled: true }
            }
        }

        // Gargantua Multi-Axis Black Hole Core
        Item {
            anchors.centerIn: parent
            z: 20
            readonly property real coreScale: vortex.progress < 0.86
                ? (0.10 + 1.22 * Math.sin(Math.min(1, vortex.progress / 0.86) * Math.PI))
                : Math.max(0, (1.0 - vortex.progress) / 0.14 * 0.10)
            width: 340
            height: 340
            scale: coreScale
            opacity: Math.min(1, vortex.progress * 4.5) * (1.0 - Math.max(0, (vortex.progress - 0.89) / 0.11))

            // Outer blazing gravitational-lensing Einstein halo
            Rectangle {
                anchors.centerIn: parent
                width: 264; height: 264; radius: 132
                color: "transparent"
                border.width: 24
                border.color: vortex.accent
                rotation: vortex.progress * 380
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 56; autoPaddingEnabled: true }
            }

            // Counter-rotating secondary orbital energy ring
            Rectangle {
                anchors.centerIn: parent
                width: 210; height: 210; radius: 105
                color: "transparent"
                border.width: 5
                border.color: vortex.accentAlt
                opacity: 0.82
                rotation: -vortex.progress * 620
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 24; autoPaddingEnabled: true }
            }

            // Upper & lower gravitational-lensed arches (Interstellar Gargantua light-bending)
            Rectangle {
                anchors.centerIn: parent
                width: 178; height: 178; radius: 89
                color: "transparent"
                border.width: 8
                border.color: "#ffffff"
                opacity: 0.55
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.9; blurMax: 22; autoPaddingEnabled: true }
            }

            // Wide tilted blazing Gargantua accretion disc (3 plasma layers)
            Item {
                anchors.centerIn: parent
                width: 440; height: 88
                rotation: -14 + vortex.progress * 26

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    border.width: 14
                    border.color: vortex.accent
                    opacity: 0.92
                    layer.enabled: vortex.active
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 30; autoPaddingEnabled: true }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 18; height: parent.height - 22
                    radius: height / 2
                    color: "transparent"
                    border.width: 5
                    border.color: vortex.accentAlt
                    opacity: 0.9
                    layer.enabled: vortex.active
                    layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 14; autoPaddingEnabled: true }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 34; height: parent.height - 42
                    radius: height / 2
                    color: "transparent"
                    border.width: 2.5
                    border.color: "#ffffff"
                    opacity: 0.95
                }
            }

            // Inner white-hot photon sphere
            Rectangle {
                anchors.centerIn: parent
                width: 146; height: 146; radius: 73
                color: "transparent"
                border.width: 4
                border.color: "#ffffff"
                opacity: 0.98
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 18; autoPaddingEnabled: true }
            }

            // Pitch-black event horizon core
            Rectangle {
                anchors.centerIn: parent
                width: 134; height: 134; radius: 67
                color: "#000000"
            }
        }
    }

    // ── STYLE 2: RETRO CRT TUBE OFF ──
    Item {
        anchors.fill: parent
        visible: vortex.style === "crt"
        readonly property real squashY: vortex.progress < 0.55
            ? Math.max(0.008, 1.0 - Math.pow(vortex.progress / 0.55, 2.2) * 0.992)
            : 0.008
        readonly property real squashX: vortex.progress < 0.55
            ? 1.0
            : Math.max(0.0, 1.0 - Math.pow((vortex.progress - 0.55) / 0.45, 1.8))

        Item {
            anchors.centerIn: parent
            width: parent.width * parent.squashX
            height: parent.height * parent.squashY
            clip: true

            ScreencopyView {
                anchors.centerIn: parent
                width: vortex.width
                height: vortex.height
                captureSource: vortex.screen
                live: false
            }

            // White phosphor over-brightening as the beam collapses
            Rectangle {
                anchors.fill: parent
                color: "#ffffff"
                opacity: Math.min(0.95, Math.pow(vortex.progress, 1.5))
            }
        }
    }

    // ── STYLE 3: CINEMATIC FADE ──
    Item {
        anchors.fill: parent
        visible: vortex.style === "fade"
        opacity: Math.max(0.0, 1.0 - vortex.progress)
        scale: 1.0 - vortex.progress * 0.04
        transformOrigin: Item.Center

        ScreencopyView {
            anchors.fill: parent
            captureSource: vortex.screen
            live: false
        }
    }

    // ── Minimal Status Pill + Esc-to-Cancel Hint (fades out once implosion commits) ──
    Rectangle {
        z: 30
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56
        width: statusRow.implicitWidth + 32
        height: 40
        radius: 20
        color: Qt.rgba(0.06, 0.07, 0.1, 0.78)
        border.width: 1
        border.color: Qt.rgba(vortex.accent.r, vortex.accent.g, vortex.accent.b, 0.5)
        opacity: Math.min(1.0, vortex.progress * 6.0) * Math.max(0.0, 1.0 - Math.max(0, (vortex.progress - 0.35) / 0.25))
        visible: opacity > 0.01

        Row {
            id: statusRow
            anchors.centerIn: parent
            spacing: 10

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: vortex.statusGlyph
                font.family: Theme.fontFamily
                font.pixelSize: 15
                color: vortex.accent
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: vortex.statusText
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
                color: "#ffffff"
            }
            Text {
                visible: vortex.canCancel
                anchors.verticalCenter: parent.verticalCenter
                text: "·  Esc to cancel"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Qt.rgba(1, 1, 1, 0.58)
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: vortex.canCancel
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: vortex.cancelNow()
        }
    }

    // ── Final Pinpoint Singularity / 4-Axis Supernova Anamorphic Star-Flash ──
    Item {
        anchors.centerIn: parent
        z: 35
        visible: vortex.spark > 0.005 && vortex.style !== "fade"
        opacity: vortex.spark

        // Expanding final shock-ring on singularity collapse
        Rectangle {
            anchors.centerIn: parent
            width: 30 + (1.0 - vortex.spark) * 280
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 4 * vortex.spark
            border.color: vortex.accent
            opacity: vortex.spark * 0.75
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 18; autoPaddingEnabled: true }
        }

        // Wide anamorphic horizontal lens flare
        Rectangle {
            anchors.centerIn: parent
            width: 520 * vortex.spark
            height: 5 * vortex.spark
            radius: 2.5
            color: "#ffffff"
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 20; autoPaddingEnabled: true }
        }

        // Accent secondary horizontal halo
        Rectangle {
            anchors.centerIn: parent
            width: 360 * vortex.spark
            height: 14 * vortex.spark
            radius: 7
            color: vortex.accent
            opacity: 0.75
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 28; autoPaddingEnabled: true }
        }

        // Vertical star flare
        Rectangle {
            anchors.centerIn: parent
            width: 5 * vortex.spark
            height: 220 * vortex.spark
            radius: 2.5
            color: vortex.accent
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 18; autoPaddingEnabled: true }
        }

        // Diagonal cross-star spikes
        Rectangle {
            anchors.centerIn: parent
            width: 180 * vortex.spark
            height: 3 * vortex.spark
            radius: 1.5
            rotation: 45
            color: "#ffffff"
            opacity: 0.75
        }
        Rectangle {
            anchors.centerIn: parent
            width: 180 * vortex.spark
            height: 3 * vortex.spark
            radius: 1.5
            rotation: -45
            color: vortex.accentAlt
            opacity: 0.75
        }

        // Pinpoint white-hot core
        Rectangle {
            anchors.centerIn: parent
            width: 32 * vortex.spark
            height: width
            radius: width / 2
            color: "#ffffff"
        }
    }
}
