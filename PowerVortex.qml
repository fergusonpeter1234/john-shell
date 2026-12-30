import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Full-screen black-hole swirl vortex animation for Power off & Restart.
// Captures the live desktop once into a ShaderEffectSource, then layers 9 concentric
// circular disks that twist and implode with differential angular velocity (inner rings
// whip and collapse first, outer rings shear and spiral in behind them — true drain/black-hole swirl).
PanelWindow {
    id: vortex

    property string action: ""          // "poweroff", "reboot", or "preview"
    property bool active: false
    property real progress: 0.0         // 0 -> 1 vortex swirl & implosion
    property real spark: 0.0            // 0 -> 1 -> 0 final singularity flash

    signal finished()

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.7), Math.max(baseCol.hslLightness, 0.65), 1)
    readonly property real diag: Math.hypot(width, height)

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

        // Hold briefly so ScreencopyView grabs the live desktop cleanly
        PauseAnimation { duration: 45 }
        ScriptAction { script: desktopTex.scheduleUpdate() }
        PauseAnimation { duration: 20 }

        // Differential black-hole swirl & implosion
        NumberAnimation {
            target: vortex
            property: "progress"
            from: 0.0
            to: 1.0
            duration: 1100
            easing.type: Easing.InOutCubic
        }

        // Singularity star-flash & collapse to pure void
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

    // Pitch-black void behind the swirling desktop
    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // Live capture of the entire screen (offscreen source for all concentric vortex rings)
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

    // 9 concentric disks stacked outer (index 0) -> inner (index 8).
    // Inner rings accelerate, twist harder, and collapse earlier so the desktop
    // visibly shears and swirls down the black hole instead of rotating rigidly.
    Repeater {
        model: 9

        Item {
            id: ring
            required property int index
            readonly property real norm: index / 8.0                      // 0 = outermost, 1 = innermost
            readonly property real ringDiam: vortex.diag * (1.06 - norm * 0.88)
            readonly property real lag: (1.0 - norm) * 0.24               // outer rings lag behind inner pull
            readonly property real t: Math.max(0.0, Math.min(1.0, (vortex.progress - lag) / (1.0 - lag)))
            readonly property real pull: Math.pow(t, 1.55)

            anchors.fill: parent
            z: index
            transformOrigin: Item.Center
            // Inner rings spin much faster than outer rings -> differential spiral swirl
            rotation: Math.pow(t, 1.35) * (135 + norm * 340)
            scale: Math.max(0.0, 1.0 - pull * (0.94 + norm * 0.06))
            opacity: Math.max(0.0, 1.0 - Math.pow(t, 2.8))

            Item {
                anchors.fill: parent
                layer.enabled: vortex.active && ring.scale > 0.01
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: ringMask
                    maskThresholdMin: 0.2
                    maskSpreadAtMin: 0.35
                }

                ShaderEffectSource {
                    anchors.fill: parent
                    sourceItem: desktopTex
                    live: false
                    smooth: true
                }

                // Progressive gravitational darkening near the event horizon
                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                    opacity: ring.pull * (0.25 + ring.norm * 0.45)
                }
            }

            // Soft feathered circular mask for this concentric band
            Item {
                id: ringMask
                width: vortex.width
                height: vortex.height
                visible: false
                layer.enabled: true
                Rectangle {
                    anchors.centerIn: parent
                    width: ring.ringDiam
                    height: ring.ringDiam
                    radius: width / 2
                    color: "#ffffff"
                }
            }
        }
    }

    // 14 luminous matter streams spiraling inward along logarithmic trajectories
    Item {
        anchors.centerIn: parent
        z: 18
        opacity: Math.min(1, vortex.progress * 3.0) * (1.0 - Math.max(0, (vortex.progress - 0.86) / 0.14))

        Repeater {
            model: 14
            Item {
                required property int index
                readonly property real baseAngle: (index / 14.0) * 360
                readonly property real phase: (index % 3) * 0.08
                readonly property real st: Math.max(0, Math.min(1, (vortex.progress - phase) / (1.0 - phase)))
                readonly property real dist: (vortex.diag * 0.42) * Math.pow(1.0 - st, 1.45)
                readonly property real angRad: (baseAngle + Math.pow(st, 1.2) * 460) * Math.PI / 180

                x: Math.cos(angRad) * dist
                y: Math.sin(angRad) * dist
                rotation: baseAngle + Math.pow(st, 1.2) * 460 + 75

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(4, (44 + (index % 4) * 14) * (1.0 - st * 0.7))
                    height: Math.max(2, 4 * (1.0 - st * 0.5))
                    radius: height / 2
                    color: index % 2 === 0 ? vortex.accent : "#ffffff"
                    opacity: Math.sin(st * Math.PI) * 0.9
                }
            }
        }
    }

    // Glowing accretion disk & pitch-black event horizon at center
    Item {
        anchors.centerIn: parent
        z: 20
        readonly property real ringScale: vortex.progress < 0.86
            ? (0.12 + 1.08 * Math.sin(Math.min(1, vortex.progress / 0.86) * Math.PI))
            : Math.max(0, (1.0 - vortex.progress) / 0.14 * 0.12)
        width: 240
        height: 240
        scale: ringScale
        rotation: vortex.progress * 380
        opacity: Math.min(1, vortex.progress * 4.0) * (1.0 - Math.max(0, (vortex.progress - 0.88) / 0.12))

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
