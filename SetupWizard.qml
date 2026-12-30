import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 1:1 replication of gentoolarp-shell's two-stage Setup Wizard:
//   1. Full-screen frosted cover (ScreencopyView + MultiEffect blur + bobbing glowing distro mark)
//   2. Docked left-side frosted glass panel with staggered Rise animations, Laptop vs Desktop
//      auto-extrapolation, live Theme/Wallpaper, Bar, Windows & Blur, and Apply completion screen.
Scope {
    id: wiz

    required property var wifi
    property bool hasBattery: true
    property bool opened: false
    property string stageMode: "welcome"    // "welcome" | "side" | "done"
    property int step: 0                    // 0..4 inside docked side panel
    property int dir: 1                     // +1 forward, -1 backward (for Rise slide direction)
    property real pageT: 1.0                // drives staggered Rise animations on step switch

    property string machine: hasBattery ? "laptop" : "desktop"
    property string selectedCompositor: Compositor.name
    property bool hasMmsg: true
    property bool hasWlrRandr: true
    property string userName: Quickshell.env("USER") || "there"
    property string hardwareModel: ""
    property var wallpapers: []
    property string currentWall: ""
    property string selectedLayout: "scrolling"

    readonly property bool covering: opened && (stageMode === "welcome" || stageMode === "done")
    readonly property bool docked: opened && stageMode === "side"

    readonly property var steps: [
        { id: "machine", label: "Computer", glyph: machine === "laptop" ? "\uF0322" : "\uF0379" },
        { id: "theme",   label: "Theme",    glyph: "\uF1FC" },
        { id: "bar",     label: "Bar",      glyph: "\uF0C9" },
        { id: "windows", label: "Windows",  glyph: "\uF009" },
        { id: "review",  label: "Review",   glyph: "\uF00C" }
    ]

    signal wallpaperPicked(string path)
    signal finished()

    // Exact SettingsUi glass & glow palette
    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#61619f")
    readonly property color uiAccent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.45), Math.max(baseCol.hslLightness, 0.62), 1)
    readonly property color uiAccentDeep: Qt.hsla(uiAccent.hslHue, uiAccent.hslSaturation, uiAccent.hslLightness * 0.72, 1)
    readonly property color uiText: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color uiTextDim: alpha(uiText, 0.62)
    readonly property color uiBgTint: Qt.color(Theme.colors.bg ?? "#101010")
    readonly property color uiGlass: alpha(Qt.darker(uiBgTint, 2.2), 0.46)
    readonly property color uiGlassThin: alpha(Qt.darker(uiBgTint, 2.2), 0.30)

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }
    function clamp01(x) { return Math.max(0, Math.min(1, x)) }

    function part(order) {
        return clamp01((pageT - order * 0.055) / 0.55)
    }

    function goTo(nextStep) {
        dir = nextStep >= step ? 1 : -1
        step = Math.max(0, Math.min(steps.length - 1, nextStep))
        pageAnim.restart()
    }

    function suggestFor(kind) {
        machine = kind
        if (kind === "laptop") {
            Config.preview("showBattery", true)
            Config.preview("scaleOffset", 1.0)
            Config.preview("widgetSpacing", 12)
            Config.preview("iconGap", 6)
            Config.preview("barOpacity", 0.34)
            Config.preview("blurEnabled", true)
            Config.preview("blurSize", 8)
            Config.preview("blurPasses", 4)
            Config.preview("blurVibrancy", 0.98)
            Compositor.applyBlur(true, 8, 4, 0.98, true)
        } else {
            Config.preview("showBattery", false)
            Config.preview("scaleOffset", 1.05)
            Config.preview("widgetSpacing", 16)
            Config.preview("iconGap", 8)
            Config.preview("barOpacity", 0.34)
            Config.preview("blurEnabled", true)
            Config.preview("blurSize", 8)
            Config.preview("blurPasses", 4)
            Config.preview("blurVibrancy", 0.98)
            Compositor.applyBlur(true, 8, 4, 0.98, true)
        }
    }

    function open() {
        machine = hasBattery ? "laptop" : "desktop"
        selectedCompositor = Compositor.name
        stageMode = "welcome"
        step = 0
        dir = 1
        opened = true
        scanWalls.running = true
        readModel.running = true
        checkMangoTools.running = true
        pageAnim.restart()
    }

    function installMangoTools() {
        const missing = []
        if (!hasWlrRandr) missing.push("wlr-randr")
        if (!hasMmsg) missing.push("mmsg")
        if (missing.length === 0) return
        const cmd = "echo '=== Installing MangoWC helpers for quickshell-lite ==='; "
            + (!hasWlrRandr ? "if command -v pacman >/dev/null 2>&1; then sudo pacman -S --needed wlr-randr; fi; " : "")
            + (!hasMmsg ? "if command -v yay >/dev/null 2>&1; then yay -S --needed mangowc-git; elif command -v paru >/dev/null 2>&1; then paru -S --needed mangowc-git; else echo 'Install mmsg (bundled with MangoWC) from your AUR helper or MangoWC build.'; fi; " : "")
            + "echo ''; read -rp 'Done. Press Enter to close...'"
        Quickshell.execDetached([
            "sh", "-c",
            "TERM_BIN=\"${TERMINAL:-foot}\"; command -v \"$TERM_BIN\" >/dev/null 2>&1 || TERM_BIN=foot; \"$TERM_BIN\" -e bash -c \"$1\"",
            "mango-install", cmd
        ])
    }

    function startDocked() {
        Compositor.focusEmptyWorkspace()
        stageMode = "side"
        step = 0
        dir = 1
        pageAnim.restart()
    }

    function cancel() {
        Config.discardTrial()
        opened = false
    }

    function applyAndFinish() {
        Config.commitTrial()
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$HOME/.cache/quickshell-lite\" && touch \"$HOME/.cache/quickshell-lite/setup-done\""])
        stageMode = "done"
        pageAnim.restart()
        finishDelay.restart()
    }

    Timer {
        id: finishDelay
        interval: 1800
        onTriggered: {
            wiz.opened = false
            wiz.finished()
        }
    }

    NumberAnimation {
        id: pageAnim
        target: wiz
        property: "pageT"
        from: 0.0
        to: 1.0
        duration: 460
        easing.type: Easing.OutCubic
    }

    Process {
        id: checkMangoTools
        command: ["sh", "-c", "printf '%s|%s\\n' \"$(command -v mmsg >/dev/null 2>&1 && echo 1 || echo 0)\" \"$(command -v wlr-randr >/dev/null 2>&1 && echo 1 || echo 0)\""]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => checkMangoTools.buf += d }
        onStarted: buf = ""
        onExited: {
            const parts = buf.trim().split("|")
            if (parts.length >= 2) {
                wiz.hasMmsg = parts[0] === "1"
                wiz.hasWlrRandr = parts[1] === "1"
            }
        }
    }

    Process {
        id: readModel
        command: ["sh", "-c", "cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null || true"]
        stdout: SplitParser { onRead: line => wiz.hardwareModel = line.trim() }
    }

    FileDialog {
        id: wizFileDialog
        title: "Choose a Wallpaper (Image or Video)"
        nameFilters: ["Images & Videos (*.jpg *.jpeg *.png *.webp *.mp4 *.webm *.mkv *.mov *.gif)", "All files (*)"]
        onAccepted: {
            const p = selectedFile.toString().replace(/^file:\/\//, "")
            if (p) wiz.pickWallpaper(decodeURIComponent(p))
        }
    }

    Process {
        id: scanWalls
        command: [
            "sh", "-c",
            "THUMB=\"$HOME/.cache/quickshell-lite/thumbs\"; mkdir -p \"$THUMB\"; " +
            "find \"$HOME/Pictures/Wallpapers\" \"$HOME/Pictures/WallHaven\" -maxdepth 2 -type f " +
            "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.gif' \\) " +
            "2>/dev/null | sort | head -n 12 | while IFS= read -r p; do " +
            "  case \"$(printf '%s' \"$p\" | tr '[:upper:]' '[:lower:]')\" in " +
            "    *.mp4|*.webm|*.mkv|*.mov|*.gif) " +
            "      base=$(printf '%s' \"$p\" | sha1sum | cut -c1-16); out=\"$THUMB/$base.jpg\"; " +
            "      [ -s \"$out\" ] || ffmpeg -nostdin -loglevel error -ss 1 -i \"$p\" -frames:v 1 -vf scale=360:-2 \"$out\" 2>/dev/null || true; " +
            "      printf '%s|%s|1\\n' \"$p\" \"$out\" ;; " +
            "    *) printf '%s|%s|0\\n' \"$p\" \"$p\" ;; " +
            "  esac; done"
        ]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => scanWalls.buf += d }
        onStarted: buf = ""
        onExited: {
            const out = []
            for (const line of buf.split("\n").map(s => s.trim()).filter(Boolean)) {
                const p = line.split("|")
                if (p.length >= 3) out.push({ path: p[0], thumb: p[1], video: p[2] === "1", name: p[0].split("/").pop().replace(/\.[^.]+$/, "").replace(/[-_]+/g, " ") })
            }
            wiz.wallpapers = out
        }
    }

    function pickWallpaper(path) {
        currentWall = path
        wallpaperPicked(path)
        Quickshell.execDetached(["python3", Qt.resolvedUrl("./scripts/palette.py").toString().replace(/^file:\/\//, ""), path])
    }

    // ── Reusable staggered Rise & gentoolarp controls ──
    component Rise: Item {
        id: r
        property int order: 0
        readonly property real t: wiz.part(order)
        default property alias inside: body.data
        Layout.fillWidth: true
        implicitHeight: body.childrenRect.height
        Item {
            id: body
            width: parent.width
            height: parent.height
            opacity: r.t
            transform: Translate { x: 46 * wiz.dir * (1 - r.t) }
        }
    }

    component BigTile: Rectangle {
        id: tile
        property string glyph: ""
        property string label: ""
        property string sub: ""
        property bool selected: false
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 168
        radius: 18
        color: selected ? wiz.alpha(wiz.uiAccent, 0.22) : tm.containsMouse ? wiz.alpha(wiz.uiText, 0.1) : wiz.uiGlass
        border.width: selected ? 2 : 1
        border.color: selected ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.12)
        scale: tm.pressed ? 0.96 : tm.containsMouse ? 1.02 : 1.0
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 180 } }

        layer.enabled: selected
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: wiz.uiAccent; shadowBlur: 0.7; shadowOpacity: 0.45; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }

        Column {
            anchors.centerIn: parent
            spacing: 10
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.glyph
                font.family: Theme.fontFamily
                font.pixelSize: 44
                color: tile.selected ? wiz.uiAccent : wiz.uiText
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.label
                font.family: Theme.fontFamily
                font.pixelSize: 16
                font.weight: Font.DemiBold
                color: wiz.uiText
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.sub
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: wiz.uiTextDim
            }
        }

        MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tile.clicked() }
    }

    component WizRow: Rectangle {
        default property alias content: inner.data
        width: parent ? parent.width : 0
        implicitHeight: Math.max(50, inner.implicitHeight + 20)
        radius: 13
        color: wiz.uiGlass
        border.width: 1; border.color: wiz.alpha(wiz.uiText, 0.08)
        RowLayout { id: inner; anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 12 }
    }

    component WizToggle: Rectangle {
        property bool checked: false
        signal toggled()
        implicitWidth: 44; implicitHeight: 24; radius: 12
        color: checked ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.14)
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter
            x: checked ? parent.width - width - 3 : 3
            color: "#ffffff"
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: toggled() }
    }

    component WizSlider: WizRow {
        id: ws
        property string label: ""
        property real value: 0
        property real minVal: 0
        property real maxVal: 1
        property string readout: ""
        signal moved(real v)

        Text { Layout.preferredWidth: 118; text: ws.label; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
        Item {
            id: wt
            Layout.fillWidth: true; height: 24
            readonly property real frac: Math.max(0, Math.min(1, (ws.value - ws.minVal) / Math.max(0.0001, ws.maxVal - ws.minVal)))
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 2.5
                color: wiz.alpha(wiz.uiText, 0.14)
                Rectangle { width: parent.width * wt.frac; height: parent.height; radius: 2.5; color: wiz.uiAccent }
            }
            Rectangle {
                width: 14; height: 14; radius: 7; anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * wt.frac - width / 2))
                color: "#ffffff"
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                function apply(mx) { ws.moved(ws.minVal + Math.max(0, Math.min(1, mx / Math.max(1, width))) * (ws.maxVal - ws.minVal)) }
                onPressed: m => apply(m.x)
                onPositionChanged: m => { if (pressed) apply(m.x) }
            }
        }
        Text { Layout.preferredWidth: 48; horizontalAlignment: Text.AlignRight; text: ws.readout; font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiTextDim }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // STAGE 1: Full-screen frosted Cover (Welcome & Done)
    // ══════════════════════════════════════════════════════════════════════════
    PanelWindow {
        id: cover
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: wiz.covering || frost.value > 0.004
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-lite-setup"
        WlrLayershell.keyboardFocus: wiz.covering ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Spring { id: frost; omega: wiz.covering ? 5.5 : 7.5; zeta: 1; target: wiz.covering ? 1 : 0 }

        ScreencopyView {
            id: still
            anchors.fill: parent
            captureSource: cover.visible && !side.visible ? cover.screen : null
            live: false
            opacity: wiz.clamp01(frost.value * 4)
            layer.enabled: true
            layer.smooth: true
            layer.textureSize: Qt.size(Math.max(1, Math.round(width / 2)), Math.max(1, Math.round(height / 2)))
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                blurEnabled: true
                blur: wiz.clamp01(frost.value)
                blurMax: 64
                blurMultiplier: 0.35
                saturation: 0.55 * wiz.clamp01(frost.value)
            }
        }

        // Frosted tint veil
        Rectangle {
            anchors.fill: parent
            opacity: wiz.clamp01(frost.value)
            gradient: Gradient {
                GradientStop { position: 0.0; color: wiz.mix(wiz.alpha(wiz.uiBgTint, 0.55), wiz.alpha(wiz.uiAccentDeep, 0.42), 0.38) }
                GradientStop { position: 1.0; color: wiz.alpha(wiz.uiBgTint, 0.62) }
            }
        }

        Item {
            anchors.centerIn: parent
            width: 680
            height: 460
            opacity: wiz.clamp01(frost.value * 1.6 - 0.55)
            scale: 0.94 + 0.06 * frost.value
            focus: wiz.covering

            Keys.onEscapePressed: wiz.cancel()
            Keys.onReturnPressed: if (wiz.stageMode === "welcome") wiz.startDocked()

            // WELCOME COVER
            Column {
                visible: wiz.stageMode === "welcome"
                anchors.centerIn: parent
                width: parent.width
                spacing: 14

                // Bobbing distro emblem with glowing MultiEffect halo
                Item {
                    id: mark
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 150; height: 150
                    property real bob: 0
                    SequentialAnimation on bob {
                        running: cover.visible
                        loops: Animation.Infinite
                        NumberAnimation { to: 1; duration: 2400; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 2400; easing.type: Easing.InOutSine }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 118; height: 118; radius: 59
                        color: wiz.uiAccent
                        opacity: 0.34 + 0.14 * mark.bob
                        layer.enabled: true
                        layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: true }
                    }
                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -6 * mark.bob
                        text: Distro.glyph
                        font.family: Theme.fontFamily
                        font.pixelSize: 88
                        color: wiz.uiText
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Hi " + wiz.userName
                    font.family: Theme.fontFamily
                    font.pixelSize: 42
                    font.weight: Font.Bold
                    color: wiz.uiText
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "setup"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    color: wiz.alpha(wiz.uiText, 0.78)
                }

                Item { width: 1; height: 12 }

                // Primary Start Setup button with glow
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 196; height: 48; radius: 24
                    color: wiz.uiAccent
                    scale: startMouse.pressed ? 0.96 : startMouse.containsMouse ? 1.04 : 1.0
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: wiz.uiAccent; shadowBlur: 0.8; shadowOpacity: 0.55; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }

                    Text {
                        anchors.centerIn: parent
                        text: "Start setup"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Qt.darker(wiz.uiAccent, 3.2)
                    }
                    MouseArea { id: startMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wiz.startDocked() }
                }

                // Quiet 2-click Skip button
                Item {
                    id: skipWrap
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 140; height: 34
                    property bool sure: false
                    Timer { id: skipReset; interval: 3000; onTriggered: skipWrap.sure = false }

                    Text {
                        anchors.centerIn: parent
                        text: skipWrap.sure ? "Skip setup?" : "Skip"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: skipWrap.sure ? Theme.colors.warn : wiz.uiTextDim
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (skipWrap.sure) wiz.cancel()
                            else { skipWrap.sure = true; skipReset.restart() }
                        }
                    }
                }
            }

            // COMPLETION COVER
            Column {
                visible: wiz.stageMode === "done"
                anchors.centerIn: parent
                spacing: 16

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 96; height: 96; radius: 48
                    color: wiz.uiAccent
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: wiz.uiAccent; shadowBlur: 1.0; shadowOpacity: 0.65; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                    Text { anchors.centerIn: parent; text: "\uF00C"; font.family: Theme.fontFamily; font.pixelSize: 42; color: Qt.darker(wiz.uiAccent, 3.2) }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "done"
                    font.family: Theme.fontFamily; font.pixelSize: 38; font.weight: Font.Bold; color: wiz.uiText
                }
            }
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // STAGE 2: Docked Left-Side Panel (Live Desktop Preview)
    // ══════════════════════════════════════════════════════════════════════════
    PanelWindow {
        id: side
        readonly property int panelWidth: 500
        anchors { top: true; bottom: true; left: true }
        implicitWidth: panelWidth + 24
        exclusiveZone: wiz.docked ? panelWidth + 16 : 0
        color: "transparent"
        visible: wiz.docked || dock.value > 0.005
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-lite-setup"
        WlrLayershell.keyboardFocus: wiz.docked ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Spring { id: dock; omega: 9; zeta: 0.92; target: wiz.docked ? 1 : 0 }

        Rectangle {
            id: glass
            width: side.panelWidth
            height: parent.height - 56
            x: 12 - (side.panelWidth + 40) * (1 - dock.value)
            y: 44
            radius: 22
            clip: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: wiz.mix(wiz.uiGlassThin, wiz.alpha(wiz.uiAccentDeep, 0.5), 0.35) }
                GradientStop { position: 0.55; color: wiz.uiGlassThin }
            }
            border.width: 1
            border.color: wiz.alpha(wiz.uiText, 0.16)

            Keys.onEscapePressed: wiz.cancel()

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                // Top stepper bar with glowing progress pills
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text { text: Distro.glyph; font.family: Theme.fontFamily; font.pixelSize: 18; color: wiz.uiAccent }
                    Text { Layout.fillWidth: true; text: "Setup Wizard"; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold; color: wiz.uiText }
                    Row {
                        spacing: 6
                        Repeater {
                            model: wiz.steps.length
                            Rectangle {
                                required property int index
                                readonly property bool now: index === wiz.step
                                width: now ? 20 : 7; height: 7; radius: 3.5
                                color: now ? wiz.uiAccent : index < wiz.step ? wiz.alpha(wiz.uiAccent, 0.55) : wiz.alpha(wiz.uiText, 0.22)
                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                layer.enabled: now
                                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: wiz.uiAccent; shadowBlur: 0.8; shadowOpacity: 0.7; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: wiz.goTo(index) }
                            }
                        }
                    }
                }

                // Scrollable animated step body
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: stepCol.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: stepCol
                        width: parent.width
                        spacing: 12

                        // ── STEP 0: Laptop or Desktop? ──
                        ColumnLayout {
                            visible: wiz.step === 0
                            Layout.fillWidth: true
                            spacing: 14

                            Rise {
                                order: 0
                                Column {
                                    width: parent.width; spacing: 4
                                    Text { text: "Laptop or desktop?"; font.family: Theme.fontFamily; font.pixelSize: 28; font.weight: Font.Bold; color: wiz.uiText }
                                    Text {
                                        text: wiz.hardwareModel !== "" ? ("Detected: " + wiz.hardwareModel) : "Picks the best bar, battery, and blur defaults automatically."
                                        font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim
                                    }
                                }
                            }

                            Rise {
                                order: 2
                                RowLayout {
                                    width: parent.width
                                    spacing: 14
                                    BigTile {
                                        glyph: "\uF0322"
                                        label: "Laptop"
                                        sub: "Battery + balanced blur"
                                        selected: wiz.machine === "laptop"
                                        onClicked: wiz.suggestFor("laptop")
                                    }
                                    BigTile {
                                        glyph: "\uF0379"
                                        label: "Desktop"
                                        sub: "Roomier bar + full blur"
                                        selected: wiz.machine === "desktop"
                                        onClicked: wiz.suggestFor("desktop")
                                    }
                                }
                            }

                            Rise {
                                order: 4
                                WizRow {
                                    Text {
                                        Layout.fillWidth: true
                                        text: wiz.machine === "laptop"
                                            ? "Laptop preset: battery shown, 34% glass bar, blur size 8 / 4 passes (98% vibrancy)."
                                            : "Desktop preset: battery hidden, 105% bar scale, wider gaps, blur size 8 / 4 passes (98% vibrancy)."
                                        font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiTextDim; wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            Rise {
                                order: 5
                                WizRow {
                                    Text { Layout.fillWidth: true; text: "Compositor"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: [
                                                { id: "hyprland", label: "Hyprland" },
                                                { id: "niri", label: "Niri" },
                                                { id: "mango", label: "MangoWC" }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool on: wiz.selectedCompositor === modelData.id
                                                width: compLbl.implicitWidth + 18; height: 28; radius: 14
                                                color: on ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.08)
                                                Text {
                                                    id: compLbl
                                                    anchors.centerIn: parent
                                                    text: modelData.label
                                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                                    font.weight: on ? Font.DemiBold : Font.Normal
                                                    color: on ? Qt.darker(wiz.uiAccent, 3.2) : wiz.uiTextDim
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        wiz.selectedCompositor = modelData.id
                                                        if (modelData.id === "mango") checkMangoTools.running = true
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Rise {
                                order: 6
                                visible: wiz.selectedCompositor === "mango" && (!wiz.hasMmsg || !wiz.hasWlrRandr)
                                Rectangle {
                                    width: parent.width
                                    implicitHeight: mangoCol.implicitHeight + 24
                                    radius: 13
                                    color: wiz.alpha(wiz.uiAccent, 0.14)
                                    border.width: 1
                                    border.color: wiz.alpha(wiz.uiAccent, 0.45)

                                    ColumnLayout {
                                        id: mangoCol
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        Text {
                                            text: "Recommended MangoWC packages"
                                            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold; color: wiz.uiText
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiTextDim
                                            text: (!wiz.hasMmsg ? "• mmsg — live workspace badges, active app icons, and instant blur & color reload.\n" : "")
                                                + (!wiz.hasWlrRandr ? "• wlr-randr — live screen detection and display scaling in Settings." : "")
                                        }
                                        Row {
                                            spacing: 8
                                            Rectangle {
                                                width: instLbl.implicitWidth + 24; height: 28; radius: 14
                                                color: wiz.uiAccent
                                                Text { id: instLbl; anchors.centerIn: parent; text: "Install missing"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold; color: Qt.darker(wiz.uiAccent, 3.2) }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: wiz.installMangoTools() }
                                            }
                                            Rectangle {
                                                width: chkLbl.implicitWidth + 20; height: 28; radius: 14
                                                color: wiz.alpha(wiz.uiText, 0.10)
                                                Text { id: chkLbl; anchors.centerIn: parent; text: "Re-check"; font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiText }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: checkMangoTools.running = true }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── STEP 1: Pick a theme ──
                        ColumnLayout {
                            visible: wiz.step === 1
                            Layout.fillWidth: true
                            spacing: 12

                            Rise {
                                order: 0
                                Column {
                                    width: parent.width; spacing: 4
                                    Text { text: "Pick a theme"; font.family: Theme.fontFamily; font.pixelSize: 28; font.weight: Font.Bold; color: wiz.uiText }
                                    Text { text: "Wallpaper + automatic OKLCH bar & Hyprland border colors."; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                                }
                            }

                            Rise {
                                order: 2
                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    rowSpacing: 10; columnSpacing: 10
                                    Repeater {
                                        model: wiz.wallpapers
                                        Rectangle {
                                            required property var modelData
                                            readonly property bool sel: wiz.currentWall === modelData.path
                                            Layout.fillWidth: true; Layout.preferredHeight: 98; radius: 13; clip: true
                                            color: wiz.uiGlass
                                            border.width: sel ? 2 : 1; border.color: sel ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.12)
                                            Image { anchors.fill: parent; source: modelData.thumb ? ("file://" + modelData.thumb) : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                                            Rectangle {
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 26; color: Qt.rgba(0, 0, 0, 0.55)
                                                Text { anchors.centerIn: parent; width: parent.width - 14; text: modelData.name; font.family: Theme.fontFamily; font.pixelSize: 10; color: "#ffffff"; elide: Text.ElideRight }
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: wiz.pickWallpaper(modelData.path) }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 98; radius: 13
                                        color: wiz.uiGlass; border.width: 1; border.color: wiz.alpha(wiz.uiText, 0.16)
                                        Column {
                                            anchors.centerIn: parent; spacing: 4
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "+"; font.family: Theme.fontFamily; font.pixelSize: 22; color: wiz.uiAccent }
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Browse…"; font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiText }
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: wizFileDialog.open() }
                                    }
                                }
                            }
                        }

                        // ── STEP 2: Bar ──
                        ColumnLayout {
                            visible: wiz.step === 2
                            Layout.fillWidth: true
                            spacing: 10

                            Rise {
                                order: 0
                                Column {
                                    width: parent.width; spacing: 4
                                    Text { text: "The bar"; font.family: Theme.fontFamily; font.pixelSize: 28; font.weight: Font.Bold; color: wiz.uiText }
                                    Text { text: "Watch changes live at the top of your screen."; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                                }
                            }
                            Rise { order: 1; WizSlider { label: "Bar Scale"; value: Config.scaleOffset; minVal: 0.75; maxVal: 1.4; readout: Math.round(Config.scaleOffset * 100) + "%"; onMoved: v => Config.preview("scaleOffset", Math.round(v * 20) / 20) } }
                            Rise { order: 2; WizSlider { label: "Bar Opacity"; value: Config.barOpacity; minVal: 0; maxVal: 1; readout: Math.round(Config.barOpacity * 100) + "%"; onMoved: v => Config.preview("barOpacity", Math.round(v * 100) / 100) } }
                            Rise { order: 3; WizSlider { label: "Widget Gap"; value: Config.widgetSpacing; minVal: 4; maxVal: 32; readout: Config.widgetSpacing + "px"; onMoved: v => Config.preview("widgetSpacing", Math.round(v)) } }
                            Rise { order: 4; WizSlider { label: "Icon Gap"; value: Config.iconGap; minVal: 2; maxVal: 16; readout: Config.iconGap + "px"; onMoved: v => Config.preview("iconGap", Math.round(v)) } }
                            Rise { order: 5; WizSlider { label: "Workspaces"; value: Config.workspaces; minVal: 1; maxVal: 10; readout: String(Config.workspaces); onMoved: v => Config.preview("workspaces", Math.round(v)) } }
                            Rise { order: 6; WizRow { Text { Layout.fillWidth: true; text: "24-hour clock"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } WizToggle { checked: Config.clock24h; onToggled: Config.preview("clock24h", !Config.clock24h) } } }
                            Rise { order: 7; WizRow { Text { Layout.fillWidth: true; text: "CPU cat"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } WizToggle { checked: Config.showCat; onToggled: Config.preview("showCat", !Config.showCat) } } }
                            Rise { order: 8; WizRow { Text { Layout.fillWidth: true; text: "Media scroller"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } WizToggle { checked: Config.showMedia; onToggled: Config.preview("showMedia", !Config.showMedia) } } }
                        }

                        // ── STEP 3: Windows & Blur ──
                        ColumnLayout {
                            visible: wiz.step === 3
                            Layout.fillWidth: true
                            spacing: 10

                            Rise {
                                order: 0
                                Column {
                                    width: parent.width; spacing: 4
                                    Text { text: "Windows"; font.family: Theme.fontFamily; font.pixelSize: 28; font.weight: Font.Bold; color: wiz.uiText }
                                    Text { text: "Tiling layout and frosted glass blur."; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                                }
                            }
                            Rise {
                                order: 1
                                WizRow {
                                    Text { Layout.fillWidth: true; text: "Tiling"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: ["dwindle", "master", "scrolling"]
                                            Rectangle {
                                                required property string modelData
                                                readonly property bool on: wiz.selectedLayout === modelData
                                                width: 74; height: 28; radius: 14
                                                color: on ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.08)
                                                Text { anchors.centerIn: parent; text: modelData; font.family: Theme.fontFamily; font.pixelSize: 11; color: on ? Qt.darker(wiz.uiAccent, 3.2) : wiz.uiTextDim }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        wiz.selectedLayout = modelData
                                                        Compositor.setLayout(modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            Rise {
                                order: 2
                                WizRow {
                                    Text { Layout.fillWidth: true; text: "Blur behind windows"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                                    WizToggle {
                                        checked: Config.blurEnabled
                                        onToggled: {
                                            const next = !Config.blurEnabled
                                            Config.preview("blurEnabled", next)
                                            Compositor.applyBlur(next, undefined, undefined, undefined, undefined)
                                        }
                                    }
                                }
                            }
                            Rise { order: 3; WizSlider { label: "Blur Size"; value: Config.blurSize; minVal: 1; maxVal: 20; readout: String(Config.blurSize); onMoved: v => { const n = Math.round(v); Config.preview("blurSize", n); Compositor.applyBlur(undefined, n, undefined, undefined, undefined) } } }
                            Rise { order: 4; WizSlider { label: "Blur Passes"; value: Config.blurPasses; minVal: 1; maxVal: 6; readout: String(Config.blurPasses); onMoved: v => { const n = Math.round(v); Config.preview("blurPasses", n); Compositor.applyBlur(undefined, undefined, n, undefined, undefined) } } }
                            Rise { order: 5; WizSlider { label: "Vibrancy"; value: Config.blurVibrancy; minVal: 0; maxVal: 1; readout: Math.round(Config.blurVibrancy * 100) + "%"; onMoved: v => { const n = Math.round(v * 100) / 100; Config.preview("blurVibrancy", n); Compositor.applyBlur(undefined, undefined, undefined, n, undefined) } } }
                        }

                        // ── STEP 4: Review ──
                        ColumnLayout {
                            visible: wiz.step === 4
                            Layout.fillWidth: true
                            spacing: 10

                            Rise {
                                order: 0
                                Column {
                                    width: parent.width; spacing: 4
                                    Text { text: "Ready to apply"; font.family: Theme.fontFamily; font.pixelSize: 28; font.weight: Font.Bold; color: wiz.uiText }
                                    Text { text: "Review your choices — Cancel reverts everything cleanly."; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                                }
                            }
                            Rise { order: 1; WizRow { Text { Layout.fillWidth: true; text: "Machine"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: wiz.machine === "laptop" ? "Laptop" : "Desktop"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } } }
                            Rise { order: 2; WizRow { Text { Layout.fillWidth: true; text: "Bar scale / opacity"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: Math.round(Config.scaleOffset * 100) + "% · " + Math.round(Config.barOpacity * 100) + "%"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } } }
                            Rise { order: 3; WizRow { Text { Layout.fillWidth: true; text: "Workspaces / Battery"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: Config.workspaces + " · " + (Config.showBattery ? "Shown" : "Hidden"); font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } } }
                            Rise { order: 4; WizRow { Text { Layout.fillWidth: true; text: "Blur"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: Config.blurEnabled ? ("size " + Config.blurSize + ", passes " + Config.blurPasses) : "Off"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } } }
                            Rise { order: 5; WizRow { Text { Layout.fillWidth: true; text: "Layout"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: wiz.selectedLayout; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } } }
                        }
                    }
                }

                // Footer navigation
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 92; height: 38; radius: 19
                        color: cbm.containsMouse ? wiz.alpha(wiz.uiText, 0.14) : wiz.alpha(wiz.uiText, 0.06)
                        Text { anchors.centerIn: parent; text: wiz.step === 0 ? "Cancel" : "Back"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                        MouseArea { id: cbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wiz.step === 0 ? wiz.cancel() : wiz.goTo(wiz.step - 1) }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        width: 108; height: 38; radius: 19
                        color: wiz.uiAccent
                        layer.enabled: true
                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: wiz.uiAccent; shadowBlur: 0.7; shadowOpacity: 0.45; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                        Text {
                            anchors.centerIn: parent
                            text: wiz.step === wiz.steps.length - 1 ? "Apply" : "Next"
                            font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
                            color: Qt.darker(wiz.uiAccent, 3.2)
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: wiz.step === wiz.steps.length - 1 ? wiz.applyAndFinish() : wiz.goTo(wiz.step + 1)
                        }
                    }
                }
            }
        }
    }
}
