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

    // ── STYLE 1: BLACK HOLE VORTEX ──
    Item {
        anchors.fill: parent
        visible: vortex.style === "vortex"

        // Gravitational anticipation: slight outward swell (0..0.18), then smooth implosion into 0
        readonly property real implodeT: Math.max(0.0, (vortex.progress - 0.14) / 0.86)
        readonly property real swell: Math.sin(Math.min(1.0, vortex.progress / 0.22) * Math.PI) * 0.035

        // Chromatic/accent ghost trail lagging slightly behind the main desktop implosion
        Item {
            anchors.fill: parent
            transformOrigin: Item.Center
            readonly property real ghostT: Math.max(0.0, parent.implodeT - 0.045)
            scale: Math.max(0.0, (1.0 + parent.swell) * (1.0 - Math.pow(ghostT, 1.35)))
            rotation: Math.pow(ghostT, 1.45) * 190
            opacity: vortex.progress > 0.18 ? Math.max(0.0, (1.0 - Math.pow(ghostT, 2.0)) * 0.34) : 0.0

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 10
                border.color: vortex.accent
                radius: ghostT * 120
                layer.enabled: vortex.active && parent.opacity > 0.01
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 28 }
            }
        }

        // Captured live desktop (windows + bar + wallpaper) spiraling smoothly into the black hole
        Item {
            id: screenRig
            anchors.fill: parent
            transformOrigin: Item.Center
            scale: Math.max(0.0, (1.0 + parent.swell) * (1.0 - Math.pow(parent.implodeT, 1.35)))
            rotation: Math.pow(parent.implodeT, 1.45) * 215
            opacity: Math.max(0.0, 1.0 - Math.pow(parent.implodeT, 2.5))

            ScreencopyView {
                anchors.fill: parent
                captureSource: vortex.screen
                live: false
            }

            // Luminous accent edge-glow as gravity pulls the desktop edges inward
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: Math.max(0, Math.sin(parent.parent.implodeT * Math.PI) * 12)
                border.color: vortex.accent
                opacity: 0.75
            }

            // Progressive gravitational darkening
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: parent.parent.implodeT * 0.5
            }
        }

        // Initial outward gravitational shockwave ring
        Rectangle {
            anchors.centerIn: parent
            visible: vortex.shock > 0.01 && vortex.shock < 0.99
            width: 80 + vortex.diag * 0.75 * vortex.shock
            height: width
            radius: width / 2
            color: "transparent"
            border.width: Math.max(1, 8 * (1.0 - vortex.shock))
            border.color: vortex.accent
            opacity: (1.0 - vortex.shock) * 0.65
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 22 }
        }

        // 28 orbiting star / matter streaks spiraling inward into the event horizon
        Item {
            anchors.centerIn: parent
            z: 15
            opacity: Math.min(1, vortex.progress * 3.5) * (1.0 - Math.max(0, (vortex.progress - 0.88) / 0.12))

            Repeater {
                model: 28
                Item {
                    required property int index
                    readonly property real baseAngle: (index / 28.0) * 360
                    readonly property real lane: (index % 5) * 0.06
                    readonly property real st: Math.max(0, Math.min(1, (vortex.progress - lane) / (1.0 - lane)))
                    readonly property real dist: (vortex.diag * (0.28 + (index % 4) * 0.08)) * Math.pow(1.0 - st, 1.55)
                    readonly property real angDeg: baseAngle + Math.pow(st, 1.2) * (380 + (index % 3) * 110)
                    readonly property real angRad: angDeg * Math.PI / 180

                    x: Math.cos(angRad) * dist
                    y: Math.sin(angRad) * dist
                    rotation: angDeg + 78

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.max(3, (26 + (index % 5) * 12) * (1.0 - st * 0.72))
                        height: Math.max(1.5, (index % 3 === 0 ? 4.0 : 2.5) * (1.0 - st * 0.5))
                        radius: height / 2
                        color: index % 3 === 0 ? "#ffffff" : (index % 2 === 0 ? vortex.accent : vortex.accentAlt)
                        opacity: Math.sin(st * Math.PI) * 0.92
                    }
                }
            }
        }

        // Multi-layered Interstellar Black Hole Core
        Item {
            anchors.centerIn: parent
            z: 20
            readonly property real coreScale: vortex.progress < 0.86
                ? (0.10 + 1.12 * Math.sin(Math.min(1, vortex.progress / 0.86) * Math.PI))
                : Math.max(0, (1.0 - vortex.progress) / 0.14 * 0.10)
            width: 280
            height: 280
            scale: coreScale
            opacity: Math.min(1, vortex.progress * 4.5) * (1.0 - Math.max(0, (vortex.progress - 0.89) / 0.11))

            // Outer glowing accretion halo
            Rectangle {
                anchors.centerIn: parent
                width: 230; height: 230; radius: 115
                color: "transparent"
                border.width: 20
                border.color: vortex.accent
                rotation: vortex.progress * 360
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 48; autoPaddingEnabled: true }
            }

            // Counter-rotating secondary orbital ring
            Rectangle {
                anchors.centerIn: parent
                width: 186; height: 186; radius: 93
                color: "transparent"
                border.width: 4
                border.color: vortex.accentAlt
                opacity: 0.72
                rotation: -vortex.progress * 520
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 20; autoPaddingEnabled: true }
            }

            // Tilted Interstellar-style elliptical accretion disc
            Item {
                anchors.centerIn: parent
                width: 310; height: 74
                rotation: -16 + vortex.progress * 28
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    border.width: 6
                    border.color: vortex.accent
                    opacity: 0.85
                    layer.enabled: vortex.active
                    layer.effect: MultiEffect { blurEnabled: true; blur: 0.9; blurMax: 22; autoPaddingEnabled: true }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 14; height: parent.height - 20
                    radius: height / 2
                    color: "transparent"
                    border.width: 2
                    border.color: "#ffffff"
                    opacity: 0.78
                }
            }

            // Inner white-hot photon ring
            Rectangle {
                anchors.centerIn: parent
                width: 140; height: 140; radius: 70
                color: "transparent"
                border.width: 3.5
                border.color: "#ffffff"
                opacity: 0.95
                layer.enabled: vortex.active
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.75; blurMax: 16; autoPaddingEnabled: true }
            }

            // Pitch-black event horizon core
            Rectangle {
                anchors.centerIn: parent
                width: 130; height: 130; radius: 65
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

    // ── Final Pinpoint Singularity / Phosphor Anamorphic Star-Flash ──
    Item {
        anchors.centerIn: parent
        z: 35
        visible: vortex.spark > 0.005 && vortex.style !== "fade"
        opacity: vortex.spark

        // Wide anamorphic horizontal lens flare
        Rectangle {
            anchors.centerIn: parent
            width: 340 * vortex.spark
            height: 4 * vortex.spark
            radius: 2
            color: "#ffffff"
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 18; autoPaddingEnabled: true }
        }

        // Accent secondary horizontal halo
        Rectangle {
            anchors.centerIn: parent
            width: 240 * vortex.spark
            height: 10 * vortex.spark
            radius: 5
            color: vortex.accent
            opacity: 0.7
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 24; autoPaddingEnabled: true }
        }

        // Vertical star flare
        Rectangle {
            anchors.centerIn: parent
            width: 4 * vortex.spark
            height: 140 * vortex.spark
            radius: 2
            color: vortex.accent
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 16; autoPaddingEnabled: true }
        }

        // Pinpoint white core
        Rectangle {
            anchors.centerIn: parent
            width: 24 * vortex.spark
            height: width
            radius: width / 2
            color: "#ffffff"
        }
    }
}
