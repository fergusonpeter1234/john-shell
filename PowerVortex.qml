import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Clean power animation overlay for Power off, Restart, and Log out.
// Supports:
//   - "crt":  Retro CRT tube collapse (vertical squash -> glowing scanline -> phosphor dot flash)
//   - "fade": Smooth cinematic fade-to-black
//   - "off":  None (instant)
// Includes an Esc-to-cancel grace window during the initial phase.
PanelWindow {
    id: vortex

    property string action: ""          // "poweroff", "reboot", "logout", or "preview"
    property string style: Config.powerAnimation
    property bool active: false
    property bool canceling: false
    property real progress: 0.0         // 0 -> 1 main animation
    property real spark: 0.0            // 0 -> 1 -> 0 CRT phosphor flash

    signal finished()

    readonly property real speed: Math.max(0.5, Math.min(2.0, Config.powerAnimSpeed || 1.0))
    readonly property bool canCancel: active && !canceling && progress < 0.30

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: action === "poweroff"
        ? Qt.color(Theme.colors.crit ?? "#ff5566")
        : Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.7), Math.max(baseCol.hslLightness, 0.65), 1)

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
        const s = overrideStyle || Config.powerAnimation || "crt"
        style = (s === "crt" || s === "fade" || s === "off") ? s : "crt"
        if (style === "off") {
            executeAction()
            return
        }
        canceling = false
        progress = 0.0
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

    Item {
        id: keyTrap
        anchors.fill: parent
        focus: vortex.active
        Keys.onEscapePressed: vortex.cancelNow()
    }

    SequentialAnimation {
        id: cancelAnim
        NumberAnimation { target: vortex; property: "progress"; to: 0.0; duration: 220; easing.type: Easing.OutCubic }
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

        NumberAnimation {
            target: vortex
            property: "progress"
            from: 0.0; to: 1.0
            duration: Math.round((vortex.style === "crt" ? 760 : 680) / vortex.speed)
            easing.type: Easing.InCubic
        }

        // CRT phosphor star-flash
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 0.0; to: 1.0
            duration: Math.round((vortex.style === "crt" ? 85 : 1) / vortex.speed)
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: vortex
            property: "spark"
            from: 1.0; to: 0.0
            duration: Math.round((vortex.style === "crt" ? 210 : 1) / vortex.speed)
            easing.type: Easing.InCubic
        }

        PauseAnimation { duration: 80 }
        ScriptAction { script: vortex.executeAction() }
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // ── STYLE 1: RETRO CRT TUBE OFF ──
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

            Rectangle {
                anchors.fill: parent
                color: "#ffffff"
                opacity: Math.min(0.95, Math.pow(vortex.progress, 1.5))
            }
        }
    }

    // ── STYLE 2: CINEMATIC FADE ──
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

    // ── Minimal Status Pill + Esc-to-Cancel Hint ──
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

    // ── CRT Phosphor Pinpoint Flash ──
    Item {
        anchors.centerIn: parent
        z: 35
        visible: vortex.spark > 0.005 && vortex.style === "crt"
        opacity: vortex.spark

        Rectangle {
            anchors.centerIn: parent
            width: 320 * vortex.spark
            height: 4 * vortex.spark
            radius: 2
            color: "#ffffff"
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 16; autoPaddingEnabled: true }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 22 * vortex.spark
            height: width
            radius: width / 2
            color: "#ffffff"
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 14; autoPaddingEnabled: true }
        }
    }
}
