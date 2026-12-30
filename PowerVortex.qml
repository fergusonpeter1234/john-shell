import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Full-screen black-hole singularity animation for Power off & Restart.
// Captures the live desktop (all windows + bar + wallpaper) via ScreencopyView,
// spirals and implodes it into a glowing event horizon at the center of the screen,
// then runs the power command (or closes cleanly in dry-run preview mode).
PanelWindow {
    id: vortex

    property string action: ""          // "poweroff", "reboot", or "preview"
    property bool active: false
    property real progress: 0.0         // 0 -> 1 implosion
    property real spark: 0.0            // 0 -> 1 -> 0 final singularity flash

    signal finished()

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.65), Math.max(baseCol.hslLightness, 0.65), 1)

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

        // Hold 1 frame so ScreencopyView captures the live desktop before imploding
        PauseAnimation { duration: 40 }

        // Implode the entire desktop into the center black hole
        NumberAnimation {
            target: vortex
            property: "progress"
            from: 0.0
            to: 1.0
            duration: 920
            easing.type: Easing.InQuint
        }

        // Singularity pinpoint flash & collapse
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 0.0
            to: 1.0
            duration: 90
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 1.0
            to: 0.0
            duration: 180
            easing.type: Easing.InCubic
        }

        PauseAnimation { duration: 100 }
        ScriptAction { script: vortex.executeAction() }
    }

    // Pure black space void behind the collapsing screen
    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // Captured live desktop (windows + bar + wallpaper) being twisted & sucked into the center
    Item {
        id: screenRig
        anchors.fill: parent
        transformOrigin: Item.Center
        scale: Math.max(0.0, 1.0 - Math.pow(vortex.progress, 0.92))
        rotation: Math.pow(vortex.progress, 1.35) * 165
        opacity: Math.max(0.0, 1.0 - Math.pow(vortex.progress, 2.4))

        ScreencopyView {
            anchors.fill: parent
            captureSource: vortex.screen
            live: false
        }

        // Radial vignette darkening toward the edges as it collapses
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: vortex.progress * 0.45
        }
    }

    // Glowing accretion disk halo around the black hole
    Item {
        anchors.centerIn: parent
        readonly property real ringScale: vortex.progress < 0.85
            ? (0.15 + 1.05 * Math.sin(Math.min(1, vortex.progress / 0.85) * Math.PI))
            : Math.max(0, (1.0 - vortex.progress) / 0.15 * 0.15)
        width: 240
        height: 240
        scale: ringScale
        rotation: vortex.progress * 320
        opacity: Math.min(1, vortex.progress * 3.5) * (1.0 - Math.max(0, (vortex.progress - 0.88) / 0.12))

        // Outer luminous accent ring
        Rectangle {
            anchors.centerIn: parent
            width: 210; height: 210; radius: 105
            color: "transparent"
            border.width: 14
            border.color: vortex.accent
            layer.enabled: vortex.active
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 40; autoPaddingEnabled: true }
        }

        // Inner white-hot photon ring
        Rectangle {
            anchors.centerIn: parent
            width: 142; height: 142; radius: 71
            color: "transparent"
            border.width: 3
            border.color: "#ffffff"
            opacity: 0.9
            layer.enabled: vortex.active
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 16; autoPaddingEnabled: true }
        }

        // Pitch-black event horizon core
        Rectangle {
            anchors.centerIn: parent
            width: 132; height: 132; radius: 66
            color: "#000000"
        }
    }

    // Final pinpoint singularity flash as everything vanishes
    Item {
        anchors.centerIn: parent
        visible: vortex.spark > 0.005
        opacity: vortex.spark

        // Horizontal star flare
        Rectangle {
            anchors.centerIn: parent
            width: 220 * vortex.spark
            height: 4 * vortex.spark
            radius: 2
            color: "#ffffff"
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 16; autoPaddingEnabled: true }
        }

        // Vertical star flare
        Rectangle {
            anchors.centerIn: parent
            width: 4 * vortex.spark
            height: 110 * vortex.spark
            radius: 2
            color: vortex.accent
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 16; autoPaddingEnabled: true }
        }

        // Core star dot
        Rectangle {
            anchors.centerIn: parent
            width: 22 * vortex.spark
            height: width
            radius: width / 2
            color: "#ffffff"
        }
    }
}
