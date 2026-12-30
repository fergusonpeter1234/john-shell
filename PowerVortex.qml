import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Full-screen black-hole shatter & vortex implosion for Power off & Restart.
// Captures the live desktop once, slices it into a 12×8 grid of 96 GPU-cropped shards
// (zero per-tile FBO overhead, smooth 60fps), tears chunks loose organically from the
// center outward, and spirals every piece into the glowing black hole until pure void.
PanelWindow {
    id: vortex

    property string action: ""          // "poweroff", "reboot", or "preview"
    property bool active: false
    property real progress: 0.0         // 0 -> 1 tear-apart & implosion
    property real spark: 0.0            // 0 -> 1 -> 0 final singularity flash

    signal finished()

    readonly property int cols: 12
    readonly property int rows: 8
    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.72), Math.max(baseCol.hslLightness, 0.65), 1)
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real maxDist: Math.hypot(cx, cy)

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-lite-vortex"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    color: "#000000"
    visible: active

    function trigger(act) {
        action = act || "preview"
        progress = 0.0
        spark = 0.0
        active = true
        seq.restart()
    }

    function executeAction() {
        if (action === "poweroff" || action === "reboot") {
            Quickshell.execDetached([
                "sh", "-c",
                '[ -d /run/systemd/system ] && exec systemctl "$1"; exec loginctl "$1"',
                "power", action
            ])
        } else {
            active = false
            finished()
        }
    }

    SequentialAnimation {
        id: seq

        // Grab a crisp live frame of the entire desktop (windows + bar + wallpaper)
        PauseAnimation { duration: 45 }
        ScriptAction { script: desktopTex.scheduleUpdate() }
        PauseAnimation { duration: 20 }

        // Tear the desktop into swirling shards and suck them into the center
        NumberAnimation {
            target: vortex
            property: "progress"
            from: 0.0
            to: 1.0
            duration: 1250
            easing.type: Easing.InOutQuad
        }

        // Pinpoint singularity star-flash & collapse
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 0.0
            to: 1.0
            duration: 85
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 1.0
            to: 0.0
            duration: 190
            easing.type: Easing.InCubic
        }

        PauseAnimation { duration: 90 }
        ScriptAction { script: vortex.executeAction() }
    }

    // Pure black void behind the crumbling desktop
    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // Hidden live desktop capture
    Item {
        id: captureHolder
        anchors.fill: parent
        visible: false
        ScreencopyView {
            anchors.fill: parent
            captureSource: vortex.screen
            live: false
        }
    }

    ShaderEffectSource {
        id: desktopTex
        anchors.fill: parent
        sourceItem: captureHolder
        live: false
        visible: false
        hideSource: true
        smooth: true
    }

    // 96 real desktop shards (12×8) tearing apart & spiraling into the black hole
    Repeater {
        model: vortex.cols * vortex.rows

        Item {
            id: shard
            required property int index

            readonly property int col: index % vortex.cols
            readonly property int row: Math.floor(index / vortex.cols)
            readonly property real tw: vortex.width / vortex.cols
            readonly property real th: vortex.height / vortex.rows

            // Resting center of this tile
            readonly property real x0: (col + 0.5) * tw
            readonly property real y0: (row + 0.5) * th
            readonly property real dx: x0 - vortex.cx
            readonly property real dy: y0 - vortex.cy
            readonly property real dist0: Math.hypot(dx, dy)
            readonly property real ang0: Math.atan2(dy, dx)
            readonly property real distNorm: dist0 / Math.max(1, vortex.maxDist)

            // Deterministic per-shard pseudo-random jitter for organic tearing
            readonly property real h1: ((Math.sin(index * 12.9898 + 78.233) * 43758.5453) % 1 + 1) % 1
            readonly property real h2: ((Math.sin(index * 93.989 + 17.13) * 24634.6345) % 1 + 1) % 1

            // Inner shards rip free first; outer shards crumble and follow into the vortex
            readonly property real startT: distNorm * 0.42 + h1 * 0.14
            readonly property real spanT: 0.44 + (1.0 - distNorm) * 0.08
            readonly property real t: Math.max(0.0, Math.min(1.0, (vortex.progress - startT) / spanT))

            // Slight outward jolt right as it tears free, then rapid spiral pull to center (0, 0)
            readonly property real tearKick: Math.sin(Math.min(1, t * 4.5) * Math.PI) * 14 * (0.4 + h2 * 0.6)
            readonly property real r: Math.max(0, dist0 * Math.pow(1.0 - t, 1.85) + tearKick * (1.0 - t))
            readonly property real swirlAng: ang0 + Math.pow(t, 1.35) * (3.6 + h1 * 2.8)

            x: vortex.cx + Math.cos(swirlAng) * r - tw / 2
            y: vortex.cy + Math.sin(swirlAng) * r - th / 2
            width: Math.ceil(tw) + 1
            height: Math.ceil(th) + 1
            z: Math.round((1.0 - distNorm) * 10)
            transformOrigin: Item.Center
            // Tumble & stretch as it gets pulled into the event horizon
            rotation: Math.pow(t, 1.25) * (240 + h2 * 420) * (index % 2 === 0 ? 1 : -1)
            scale: Math.max(0.0, 1.0 - Math.pow(t, 1.65))
            opacity: Math.max(0.0, 1.0 - Math.pow(t, 2.6))
            visible: t < 0.995

            ShaderEffectSource {
                anchors.fill: parent
                sourceItem: desktopTex
                sourceRect: Qt.rect(shard.col * shard.tw, shard.row * shard.th, shard.tw, shard.th)
                live: false
                smooth: true
            }

            // Glowing hot rim on the shard once it tears loose
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: shard.t > 0.02 ? 1.2 : 0
                border.color: Qt.rgba(vortex.accent.r, vortex.accent.g, vortex.accent.b, Math.sin(shard.t * Math.PI) * 0.75)
            }
        }
    }

    // 16 luminous accretion sparks spiraling into the center
    Item {
        anchors.centerIn: parent
        z: 18
        opacity: Math.min(1, vortex.progress * 3.5) * (1.0 - Math.max(0, (vortex.progress - 0.88) / 0.12))

        Repeater {
            model: 16
            Item {
                required property int index
                readonly property real baseAngle: (index / 16.0) * 360
                readonly property real phase: (index % 4) * 0.07
                readonly property real st: Math.max(0, Math.min(1, (vortex.progress - phase) / (1.0 - phase)))
                readonly property real dist: (vortex.maxDist * 0.85) * Math.pow(1.0 - st, 1.55)
                readonly property real angRad: (baseAngle + Math.pow(st, 1.25) * 500) * Math.PI / 180

                x: Math.cos(angRad) * dist
                y: Math.sin(angRad) * dist
                rotation: baseAngle + Math.pow(st, 1.25) * 500 + 75

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(4, (38 + (index % 4) * 14) * (1.0 - st * 0.75))
                    height: Math.max(2, 3.5 * (1.0 - st * 0.5))
                    radius: height / 2
                    color: index % 2 === 0 ? vortex.accent : "#ffffff"
                    opacity: Math.sin(st * Math.PI) * 0.9
                }
            }
        }
    }

    // Glowing accretion disk & pitch-black event horizon at the center
    Item {
        anchors.centerIn: parent
        z: 20
        readonly property real ringScale: vortex.progress < 0.88
            ? (0.10 + 1.10 * Math.sin(Math.min(1, vortex.progress / 0.88) * Math.PI))
            : Math.max(0, (1.0 - vortex.progress) / 0.12 * 0.10)
        width: 240
        height: 240
        scale: ringScale
        rotation: vortex.progress * 420
        opacity: Math.min(1, vortex.progress * 4.0) * (1.0 - Math.max(0, (vortex.progress - 0.90) / 0.10))

        Rectangle {
            anchors.centerIn: parent
            width: 214; height: 214; radius: 107
            color: "transparent"
            border.width: 16
            border.color: vortex.accent
            layer.enabled: vortex.active
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 42; autoPaddingEnabled: true }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 140; height: 140; radius: 70
            color: "transparent"
            border.width: 3
            border.color: "#ffffff"
            opacity: 0.92
            layer.enabled: vortex.active
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 16; autoPaddingEnabled: true }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 130; height: 130; radius: 65
            color: "#000000"
        }
    }

    // Final pinpoint singularity star-flash
    Item {
        anchors.centerIn: parent
        z: 25
        visible: vortex.spark > 0.005
        opacity: vortex.spark

        Rectangle {
            anchors.centerIn: parent
            width: 230 * vortex.spark
            height: 4 * vortex.spark
            radius: 2
            color: "#ffffff"
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 16; autoPaddingEnabled: true }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 4 * vortex.spark
            height: 115 * vortex.spark
            radius: 2
            color: vortex.accent
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 16; autoPaddingEnabled: true }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 22 * vortex.spark
            height: width
            radius: width / 2
            color: "#ffffff"
        }
    }
}
