import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Docked left-side live-preview Setup Wizard modeled after gentoolarp-shell's setup.qml.
// Sits beside your desktop so every theme, bar, and blur tweak previews live in real time.
PanelWindow {
    id: wiz

    required property var wifi
    property bool opened: false
    property int step: 0
    property var wallpapers: []
    property string currentWall: ""
    property string selectedLayout: "scrolling"

    readonly property var steps: [
        { id: "welcome", label: "Welcome", glyph: "\uF17C" },
        { id: "theme",   label: "Theme",   glyph: "\uF1FC" },
        { id: "bar",     label: "Bar",     glyph: "\uF0C9" },
        { id: "windows", label: "Windows", glyph: "\uF009" },
        { id: "review",  label: "Review",  glyph: "\uF00C" }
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

    function open() {
        step = 0
        opened = true
        scanWalls.running = true
        panel.forceActiveFocus()
    }

    function cancel() {
        Config.discardTrial()
        opened = false
    }

    function applyAndFinish() {
        Config.commitTrial()
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$HOME/.cache/quickshell-lite\" && touch \"$HOME/.cache/quickshell-lite/setup-done\""])
        opened = false
        finished()
    }

    Spring { id: dock; target: wiz.opened ? 1 : 0; omega: 11; zeta: 0.9 }

    visible: opened || dock.value > 0.005
    anchors { top: true; bottom: true; left: true }
    implicitWidth: 440
    exclusiveZone: opened ? 440 : 0
    color: "transparent"
    WlrLayershell.namespace: "quickshell-lite-setup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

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
                if (p.length >= 3) out.push({ path: p[0], thumb: p[1], video: p[2] === "1", name: p[0].split("/").pop().replace(/\.[^.]+$/, "") })
            }
            wiz.wallpapers = out
        }
    }

    function pickWallpaper(path) {
        currentWall = path
        wallpaperPicked(path)
        Quickshell.execDetached(["python3", Qt.resolvedUrl("./scripts/palette.py").toString().replace(/^file:\/\//, ""), path])
    }

    component WizRow: Rectangle {
        default property alias content: inner.data
        Layout.fillWidth: true
        implicitHeight: Math.max(48, inner.implicitHeight + 20)
        radius: 12
        color: wiz.uiGlass
        border.width: 1; border.color: wiz.alpha(wiz.uiText, 0.08)
        RowLayout { id: inner; anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10 }
    }

    component WizToggle: Rectangle {
        property bool checked: false
        signal toggled()
        implicitWidth: 42; implicitHeight: 24; radius: 12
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

        Text { Layout.preferredWidth: 108; text: ws.label; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
        Item {
            id: wt
            Layout.fillWidth: true; height: 22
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
        Text { Layout.preferredWidth: 46; horizontalAlignment: Text.AlignRight; text: ws.readout; font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiTextDim }
    }

    // ── Docked Side Card ──
    Rectangle {
        id: panel
        width: 416
        height: parent.height - 56
        x: 12 - (1 - dock.value) * 440
        y: 44
        radius: 18
        clip: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: wiz.mix(wiz.uiGlassThin, wiz.alpha(wiz.uiAccentDeep, 0.5), 0.35) }
            GradientStop { position: 0.55; color: wiz.uiGlassThin }
        }
        border.width: 1
        border.color: wiz.alpha(wiz.uiText, 0.14)

        Keys.onEscapePressed: wiz.cancel()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            // Header + glowing progress dots
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { text: Distro.glyph; font.family: Theme.fontFamily; font.pixelSize: 18; color: wiz.uiAccent }
                Text { Layout.fillWidth: true; text: "Setup Wizard"; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.DemiBold; color: wiz.uiText }
                Row {
                    spacing: 6
                    Repeater {
                        model: wiz.steps.length
                        Rectangle {
                            required property int index
                            readonly property bool now: index === wiz.step
                            width: now ? 18 : 7; height: 7; radius: 3.5
                            color: now ? wiz.uiAccent : index < wiz.step ? wiz.alpha(wiz.uiAccent, 0.55) : wiz.alpha(wiz.uiText, 0.22)
                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            layer.enabled: now
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: wiz.uiAccent; shadowBlur: 0.8; shadowOpacity: 0.7; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: wiz.step = index }
                        }
                    }
                }
            }

            Text {
                text: wiz.steps[wiz.step].label
                font.family: Theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.DemiBold
                color: wiz.uiText
            }

            // Step body
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: stepCol.implicitHeight
                clip: true

                ColumnLayout {
                    id: stepCol
                    width: parent.width
                    spacing: 10

                    // STEP 0: Welcome
                    ColumnLayout {
                        visible: wiz.step === 0
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            text: "Customize your bar, wallpaper, colors, and blur right beside your live desktop. Nothing is saved until you hit Apply."
                            font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim; wrapMode: Text.WordWrap
                        }
                        WizRow {
                            Text { Layout.fillWidth: true; text: "System"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                            Text { text: Distro.distroName; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                        }
                        WizRow {
                            Text { Layout.fillWidth: true; text: "Network"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                            Text { text: wiz.wifi.connected ? wiz.wifi.ssid : "Not connected"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                        }
                        WizRow {
                            Text { Layout.fillWidth: true; text: "Mullvad VPN"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim }
                            Text { text: wiz.wifi.vpnConnected ? "Connected" : "Off"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.wifi.vpnConnected ? Theme.colors.good : wiz.uiTextDim }
                        }
                    }

                    // STEP 1: Theme & Wallpaper
                    ColumnLayout {
                        visible: wiz.step === 1
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            text: "Pick an image or video wallpaper. Both your bar and Hyprland borders recolor automatically."
                            font.family: Theme.fontFamily; font.pixelSize: 11; color: wiz.uiTextDim; wrapMode: Text.WordWrap
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: 10; columnSpacing: 10
                            Repeater {
                                model: wiz.wallpapers
                                Rectangle {
                                    required property var modelData
                                    readonly property bool sel: wiz.currentWall === modelData.path
                                    Layout.fillWidth: true; Layout.preferredHeight: 92; radius: 12; clip: true
                                    color: wiz.uiGlass
                                    border.width: sel ? 2 : 1; border.color: sel ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.12)
                                    Image { anchors.fill: parent; source: modelData.thumb ? ("file://" + modelData.thumb) : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                                    Rectangle {
                                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 24; color: Qt.rgba(0, 0, 0, 0.55)
                                        Text { anchors.centerIn: parent; width: parent.width - 12; text: modelData.name; font.family: Theme.fontFamily; font.pixelSize: 10; color: "#ffffff"; elide: Text.ElideRight }
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: wiz.pickWallpaper(modelData.path) }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 92; radius: 12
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

                    // STEP 2: Bar
                    ColumnLayout {
                        visible: wiz.step === 2
                        Layout.fillWidth: true
                        spacing: 10
                        WizSlider { label: "Bar Scale"; value: Config.scaleOffset; minVal: 0.75; maxVal: 1.4; readout: Math.round(Config.scaleOffset * 100) + "%"; onMoved: v => Config.preview("scaleOffset", Math.round(v * 20) / 20) }
                        WizSlider { label: "Bar Opacity"; value: Config.barOpacity; minVal: 0; maxVal: 1; readout: Math.round(Config.barOpacity * 100) + "%"; onMoved: v => Config.preview("barOpacity", Math.round(v * 100) / 100) }
                        WizSlider { label: "Widget Gap"; value: Config.widgetSpacing; minVal: 4; maxVal: 32; readout: Config.widgetSpacing + "px"; onMoved: v => Config.preview("widgetSpacing", Math.round(v)) }
                        WizSlider { label: "Icon Gap"; value: Config.iconGap; minVal: 2; maxVal: 16; readout: Config.iconGap + "px"; onMoved: v => Config.preview("iconGap", Math.round(v)) }
                        WizSlider { label: "Workspaces"; value: Config.workspaces; minVal: 1; maxVal: 10; readout: String(Config.workspaces); onMoved: v => Config.preview("workspaces", Math.round(v)) }
                        WizRow { Text { Layout.fillWidth: true; text: "24-hour clock"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } WizToggle { checked: Config.clock24h; onToggled: Config.preview("clock24h", !Config.clock24h) } }
                        WizRow { Text { Layout.fillWidth: true; text: "CPU cat"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } WizToggle { checked: Config.showCat; onToggled: Config.preview("showCat", !Config.showCat) } }
                        WizRow { Text { Layout.fillWidth: true; text: "Media scroller"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } WizToggle { checked: Config.showMedia; onToggled: Config.preview("showMedia", !Config.showMedia) } }
                    }

                    // STEP 3: Windows & Blur
                    ColumnLayout {
                        visible: wiz.step === 3
                        Layout.fillWidth: true
                        spacing: 10
                        WizRow {
                            Text { Layout.fillWidth: true; text: "Layout"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                            Row {
                                spacing: 4
                                Repeater {
                                    model: ["dwindle", "master", "scrolling"]
                                    Rectangle {
                                        required property string modelData
                                        readonly property bool on: wiz.selectedLayout === modelData
                                        width: 68; height: 26; radius: 13
                                        color: on ? wiz.uiAccent : wiz.alpha(wiz.uiText, 0.08)
                                        Text { anchors.centerIn: parent; text: modelData; font.family: Theme.fontFamily; font.pixelSize: 10; color: on ? Qt.darker(wiz.uiAccent, 3.2) : wiz.uiTextDim }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                wiz.selectedLayout = modelData
                                                Quickshell.execDetached(["hyprctl", "eval", "hl.config({ general = { layout = \"" + modelData + "\" } })"])
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        WizRow {
                            Text { Layout.fillWidth: true; text: "Blur behind windows"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                            WizToggle {
                                checked: Config.blurEnabled
                                onToggled: {
                                    const next = !Config.blurEnabled
                                    Config.preview("blurEnabled", next)
                                    Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { enabled = " + next + " } } })"])
                                }
                            }
                        }
                        WizSlider {
                            label: "Blur Size"; value: Config.blurSize; minVal: 1; maxVal: 20; readout: String(Config.blurSize)
                            onMoved: v => { const n = Math.round(v); Config.preview("blurSize", n); Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { size = " + n + " } } })"]) }
                        }
                        WizSlider {
                            label: "Blur Passes"; value: Config.blurPasses; minVal: 1; maxVal: 6; readout: String(Config.blurPasses)
                            onMoved: v => { const n = Math.round(v); Config.preview("blurPasses", n); Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { passes = " + n + " } } })"]) }
                        }
                        WizSlider {
                            label: "Vibrancy"; value: Config.blurVibrancy; minVal: 0; maxVal: 1; readout: Math.round(Config.blurVibrancy * 100) + "%"
                            onMoved: v => { const n = Math.round(v * 100) / 100; Config.preview("blurVibrancy", n); Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { vibrancy = " + n + " } } })"]) }
                        }
                    }

                    // STEP 4: Review
                    ColumnLayout {
                        visible: wiz.step === 4
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            text: "Everything looks good? Click Apply to save your settings, or Cancel to revert."
                            font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim; wrapMode: Text.WordWrap
                        }
                        WizRow { Text { Layout.fillWidth: true; text: "Bar scale / opacity"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: Math.round(Config.scaleOffset * 100) + "% · " + Math.round(Config.barOpacity * 100) + "%"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } }
                        WizRow { Text { Layout.fillWidth: true; text: "Workspaces"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: String(Config.workspaces); font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } }
                        WizRow { Text { Layout.fillWidth: true; text: "Blur"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: Config.blurEnabled ? ("size " + Config.blurSize + ", passes " + Config.blurPasses) : "Off"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } }
                        WizRow { Text { Layout.fillWidth: true; text: "Layout"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiTextDim } Text { text: wiz.selectedLayout; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText } }
                    }
                }
            }

            // Footer nav
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 82; height: 34; radius: 10
                    color: cbm.containsMouse ? wiz.alpha(wiz.uiText, 0.14) : wiz.alpha(wiz.uiText, 0.06)
                    Text { anchors.centerIn: parent; text: wiz.step === 0 ? "Cancel" : "Back"; font.family: Theme.fontFamily; font.pixelSize: 12; color: wiz.uiText }
                    MouseArea { id: cbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wiz.step === 0 ? wiz.cancel() : (wiz.step -= 1) }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    width: 96; height: 34; radius: 10
                    color: wiz.uiAccent
                    Text {
                        anchors.centerIn: parent
                        text: wiz.step === wiz.steps.length - 1 ? "Apply" : "Next"
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                        color: Qt.darker(wiz.uiAccent, 3.2)
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: wiz.step === wiz.steps.length - 1 ? wiz.applyAndFinish() : (wiz.step += 1)
                    }
                }
            }
        }
    }
}
