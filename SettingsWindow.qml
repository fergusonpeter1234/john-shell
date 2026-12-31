import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Full-size centered FloatingWindow replicating gentoolarp-shell's settings.qml:
// native Hyprland window blur (no transparent sharp text bleed-through!), glassThin gradient,
// MultiEffect accent glow, sidebar pill tabs, card rows, and live bar preview.
FloatingWindow {
    id: win

    title: "Shell Settings"
    implicitWidth: 980
    implicitHeight: 660
    minimumSize: Qt.size(760, 500)
    color: "transparent"
    visible: opened

    onClosed: {
        if (opened) cancelAndClose()
    }

    required property var wifi
    property int volume: 0
    property bool muted: false
    property bool opened: false
    property int tab: 0                 // 0: Bar, 1: Themes, 2: Appearance, 3: Windows, 4: Display, 5: System
    property int tabDir: 1
    property string activeSlider: ""
    readonly property bool previewing: activeSlider !== ""

    property var wallpapers: []
    property string currentWall: ""
    property var monitors: []
    property var cursorThemes: []
    property string wallStatus: ""
    property string currentLayout: "scrolling"
    property int followMouse: 1

    signal wallpaperPicked(string path)
    signal openSetupWizard()
    signal openBarCustomizer()
    signal previewPowerAnimation(string style)
    signal volumeChangedByUser(real value)
    signal muteToggled()
    signal dismissed()

    // ── Exact SettingsUi.qml glass & glow color recipe ──
    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#61619f")
    readonly property color uiAccent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.45), Math.max(baseCol.hslLightness, 0.62), 1)
    readonly property color uiAccentDeep: Qt.hsla(uiAccent.hslHue, uiAccent.hslSaturation, uiAccent.hslLightness * 0.72, 1)
    readonly property color uiText: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color uiTextDim: alpha(uiText, 0.62)
    readonly property color uiBgTint: Qt.color(Theme.colors.bg ?? "#101010")
    readonly property color uiGlass: alpha(Qt.darker(uiBgTint, 2.2), 0.46)
    readonly property color uiGlassThin: alpha(Qt.darker(uiBgTint, 2.2), 0.30)
    readonly property color uiPanel: alpha(Qt.darker(uiBgTint, 2.5), 0.30)

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }

    function switchTab(idx) {
        if (idx === tab) return
        tabDir = idx > tab ? 1 : -1
        tab = idx
        contentFlick.contentY = 0
        tabAnim.restart()
    }

    function open(initialTab) {
        if (initialTab !== undefined) tab = initialTab
        activeSlider = ""
        opened = true
        contentFlick.contentY = 0
        Deps.refresh()
        scanWalls.running = true
        scanMonitors.running = true
        scanCursors.running = true
        card.forceActiveFocus()
        tabAnim.restart()
    }

    function cancelAndClose() {
        activeSlider = ""
        Config.discardTrial()
        opened = false
        dismissed()
    }

    function saveAndClose() {
        activeSlider = ""
        Config.commitTrial()
        opened = false
        dismissed()
    }

    // Native Hyprland window blur applies automatically to FloatingWindow!

    FileDialog {
        id: wallFileDialog
        title: "Choose a Wallpaper (Image or Video)"
        nameFilters: [
            "Images & Videos (*.jpg *.jpeg *.png *.webp *.mp4 *.webm *.mkv *.mov *.gif)",
            "Images (*.jpg *.jpeg *.png *.webp)",
            "Videos (*.mp4 *.webm *.mkv *.mov *.gif)",
            "All files (*)"
        ]
        onAccepted: {
            const p = selectedFile.toString().replace(/^file:\/\//, "")
            if (p) win.addCustomWallpaper(decodeURIComponent(p))
        }
    }

    Process {
        id: scanWalls
        command: [
            "sh", "-c",
            "THUMB=\"$HOME/.cache/quickshell-lite/thumbs\"; mkdir -p \"$THUMB\"; " +
            "find \"$HOME/Pictures/Wallpapers\" \"$HOME/Pictures/WallHaven\" -maxdepth 2 -type f " +
            "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' -o -iname '*.gif' \\) " +
            "2>/dev/null | sort | head -n 36 | while IFS= read -r p; do " +
            "  case \"$(printf '%s' \"$p\" | tr '[:upper:]' '[:lower:]')\" in " +
            "    *.mp4|*.webm|*.mkv|*.mov|*.gif) " +
            "      base=$(printf '%s' \"$p\" | sha1sum | cut -c1-16); " +
            "      out=\"$THUMB/$base.jpg\"; " +
            "      [ -s \"$out\" ] || ffmpeg -nostdin -loglevel error -ss 1 -i \"$p\" -frames:v 1 -vf scale=480:-2 \"$out\" 2>/dev/null || ffmpeg -nostdin -loglevel error -i \"$p\" -frames:v 1 -vf scale=480:-2 \"$out\" 2>/dev/null || true; " +
            "      printf '%s|%s|1\\n' \"$p\" \"$out\" ;; " +
            "    *) printf '%s|%s|0\\n' \"$p\" \"$p\" ;; " +
            "  esac; " +
            "done"
        ]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => scanWalls.buf += d }
        onStarted: buf = ""
        onExited: {
            const lines = buf.split("\n").map(s => s.trim()).filter(Boolean)
            const list = []
            for (const line of lines) {
                const parts = line.split("|")
                if (parts.length < 3) continue
                list.push({
                    path: parts[0],
                    thumb: parts[1],
                    name: parts[0].split("/").pop().replace(/\.[^.]+$/, "").replace(/[-_]+/g, " "),
                    video: parts[2] === "1"
                })
            }
            win.wallpapers = list
        }
    }

    Process {
        id: addWallProc
        onExited: code => {
            if (code === 0) {
                scanWalls.running = true
                win.wallStatus = "Added & applied!"
            } else {
                win.wallStatus = "Could not add that file"
            }
        }
    }

    function addCustomWallpaper(rawPath) {
        const clean = rawPath.trim().replace(/^~(?=\/|$)/, Quickshell.env("HOME"))
        if (!clean) return
        win.wallStatus = "Adding wallpaper…"
        addWallProc.command = [
            "sh", "-c",
            "src=\"$1\"; [ -f \"$src\" ] || exit 1; " +
            "mkdir -p \"$HOME/Pictures/Wallpapers\"; " +
            "dest=\"$HOME/Pictures/Wallpapers/$(basename \"$src\")\"; " +
            "[ \"$src\" = \"$dest\" ] || cp -f \"$src\" \"$dest\"; " +
            "printf '%s\\n' \"$dest\" > \"$HOME/.cache/quickshell-lite/wallpaper\"; " +
            "\"$HOME/.config/quickshell-lite/scripts/wallpaper-set.sh\" \"$dest\" >/dev/null 2>&1 || true; " +
            "python3 \"$HOME/.config/quickshell-lite/scripts/palette.py\" \"$dest\" >/dev/null 2>&1",
            "addwp", clean
        ]
        addWallProc.running = true
    }

    Process {
        id: scanMonitors
        command: Compositor.isHyprland
            ? ["hyprctl", "monitors", "-j"]
            : Compositor.isNiri
              ? ["niri", "msg", "-j", "outputs"]
              : ["sh", "-c", "command -v wlr-randr >/dev/null && wlr-randr --json 2>/dev/null || echo '[]'"]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => scanMonitors.buf += d }
        onStarted: buf = ""
        onExited: {
            try {
                const parsed = JSON.parse(buf || "[]")
                if (Array.isArray(parsed)) {
                    win.monitors = parsed.map(m => {
                        if (m.modes && Array.isArray(m.modes)) {
                            const cur = m.modes.find(x => x.current) || m.modes[0] || {}
                            return {
                                name: m.name || "output",
                                description: m.description || m.name || "output",
                                width: cur.width || 1920,
                                height: cur.height || 1080,
                                refreshRate: cur.refresh || 60,
                                scale: m.scale || 1.0
                            }
                        }
                        return m
                    })
                } else if (parsed && typeof parsed === "object") {
                    win.monitors = Object.keys(parsed).map(k => ({
                        name: k,
                        description: parsed[k].make ? (parsed[k].make + " " + (parsed[k].model || "")) : k,
                        width: parsed[k].logical?.width || 1920,
                        height: parsed[k].logical?.height || 1080,
                        refreshRate: 60,
                        scale: parsed[k].logical?.scale || 1.0
                    }))
                }
            } catch (e) { win.monitors = [] }
        }
    }

    Process {
        id: scanCursors
        command: ["sh", "-c", "find /usr/share/icons \"$HOME/.local/share/icons\" \"$HOME/.icons\" -maxdepth 2 -type d -name cursors 2>/dev/null | xargs -r -n1 dirname | xargs -r -n1 basename | sort -u | head -n 20"]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => scanCursors.buf += d }
        onStarted: buf = ""
        onExited: {
            const list = buf.split("\n").map(s => s.trim()).filter(Boolean)
            win.cursorThemes = list.length > 0 ? list : ["Adwaita"]
        }
    }

    Process {
        id: applyWallProc
        onExited: code => { if (code === 0) win.wallStatus = "Theme matched!" }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/quickshell-lite/wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: win.currentWall = text().trim()
    }

    function applyWallpaper(path) {
        currentWall = path
        wallStatus = "Matching colors…"
        wallpaperPicked(path)
        applyWallProc.command = ["python3", Qt.resolvedUrl("./scripts/palette.py").toString().replace(/^file:\/\//, ""), path]
        applyWallProc.running = true
    }

    // ── Exact gentoolarp-shell styled controls ──
    component SectionHead: Text {
        font.family: Theme.fontFamily
        font.pixelSize: 10
        font.weight: Font.DemiBold
        font.letterSpacing: 1.1
        color: win.alpha(win.uiAccent, 0.85)
        topPadding: 6
        opacity: win.previewing ? 0.14 : 1.0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    component CardRow: Rectangle {
        default property alias content: rowInner.data
        property bool dimmed: win.previewing
        property bool unavailable: false
        enabled: !unavailable
        Layout.fillWidth: true
        implicitHeight: Math.max(54, rowInner.implicitHeight + 24)
        radius: 13
        color: win.uiGlass
        border.width: 1
        border.color: win.alpha(win.uiText, 0.08)
        opacity: dimmed ? 0.14 : unavailable ? 0.42 : 1.0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        RowLayout {
            id: rowInner
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 14
        }
    }

    component PillToggle: Item {
        id: sw
        property bool checked: false
        signal toggled()
        implicitWidth: 48
        implicitHeight: 28

        Spring { id: k; omega: 20; zeta: 0.7; target: sw.checked ? 1 : 0 }
        Component.onCompleted: k.snap()

        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 8
            height: parent.height + 4
            radius: height / 2
            color: win.uiAccent
            opacity: 0.5 * Math.max(0, Math.min(1, k.value))
            visible: opacity > 0.01
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 16 }
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: win.mix(win.alpha(win.uiText, 0.12), win.uiAccent, Math.max(0, Math.min(1, k.value)))
            border.width: 1
            border.color: win.alpha(win.uiText, 0.1 * (1 - Math.max(0, Math.min(1, k.value))))
        }

        Rectangle {
            x: 3 + (sw.width - 28) * k.value + (swm.pressed ? (sw.checked ? -3 : 0) : 0)
            anchors.verticalCenter: parent.verticalCenter
            width: 22 + (swm.pressed ? 3 : 0)
            height: 22
            radius: 11
            color: sw.checked ? Qt.lighter(win.uiAccent, 1.55) : "#ffffff"
            Behavior on width { NumberAnimation { duration: 120 } }
        }

        MouseArea { id: swm; anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { cogSpin.target += 60; sw.toggled() } }
    }

    component SegChoice: Item {
        id: seg
        property var options: []   // [{ value, label }]
        property var value: ""
        signal picked(var v)

        readonly property int sel: {
            for (let i = 0; i < options.length; i++) {
                if (options[i].value === value) return i
            }
            return -1
        }

        implicitWidth: segRow.implicitWidth + 8
        implicitHeight: 36

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: win.alpha(win.uiText, 0.06)
            border.width: 1
            border.color: win.alpha(win.uiText, 0.08)
        }

        Spring { id: cx; omega: 18; zeta: 0.8; target: { segRow.implicitWidth; return segRep.itemAt(seg.sel)?.x ?? 0 } }
        Spring { id: cw; omega: 18; zeta: 0.8; target: { segRow.implicitWidth; return segRep.itemAt(seg.sel)?.width ?? 0 } }
        Component.onCompleted: Qt.callLater(() => { cx.snap(); cw.snap() })

        Item {
            visible: seg.sel >= 0
            x: 4 + cx.value
            y: 3
            width: Math.max(0, cw.value)
            height: seg.height - 6
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: win.uiAccent
                opacity: 0.5
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 14 }
            }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: win.alpha(win.uiAccent, 0.3)
                border.width: 1
                border.color: win.alpha(win.uiAccent, 0.65)
            }
        }

        Row {
            id: segRow
            x: 4
            height: parent.height

            Repeater {
                id: segRep
                model: seg.options
                Item {
                    required property var modelData
                    required property int index
                    readonly property bool active: seg.sel === index
                    width: lbl.implicitWidth + 24
                    height: segRow.height
                    scale: sm.pressed ? 0.92 : sm.containsMouse ? 1.06 : 1.0
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }

                    Text {
                        id: lbl
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: active ? Font.DemiBold : Font.Normal
                        color: active ? win.uiText : win.uiTextDim
                        Behavior on color { ColorAnimation { duration: 160 } }
                    }
                    MouseArea {
                        id: sm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { cogSpin.target += 60; seg.picked(modelData.value) }
                    }
                }
            }
        }
    }

    component SliderCard: Rectangle {
        id: sCard
        property string sliderId: ""
        property string label: ""
        property string desc: ""
        property real value: 0
        property real minVal: 0
        property real maxVal: 1
        property string readout: ""
        property bool unavailable: false
        readonly property bool isActive: win.activeSlider === sliderId
        signal moved(real v)
        signal committed(real v)

        enabled: !unavailable
        Layout.fillWidth: true
        implicitHeight: 58
        radius: 13
        color: isActive ? win.alpha(Qt.darker(win.uiBgTint, 2.5), 0.72) : win.uiGlass
        border.width: 1
        border.color: isActive ? win.alpha(win.uiAccent, 0.6) : win.alpha(win.uiText, 0.08)
        opacity: (win.previewing && !isActive) ? 0.14 : unavailable ? 0.42 : 1.0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 16

            ColumnLayout {
                Layout.preferredWidth: 195
                Layout.maximumWidth: 210
                spacing: 1
                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: sCard.label; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                Text { Layout.fillWidth: true; elide: Text.ElideRight; visible: sCard.desc !== ""; text: sCard.desc; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
            }

            Item {
                id: track
                Layout.fillWidth: true
                height: 26
                readonly property real frac: Math.max(0, Math.min(1, (sCard.value - sCard.minVal) / Math.max(0.0001, sCard.maxVal - sCard.minVal)))
                Spring { id: fs; omega: 26; zeta: 1; target: track.frac }
                Component.onCompleted: fs.snap()

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 6; radius: 3
                    color: win.alpha(win.uiText, 0.12)
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(6, parent.width * fs.value); height: 8; radius: 4
                    color: win.uiAccent; opacity: 0.55
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 12 }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(6, parent.width * fs.value); height: 6; radius: 3
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: win.uiAccentDeep }
                        GradientStop { position: 1; color: win.uiAccent }
                    }
                }
                Rectangle {
                    readonly property real kSize: sMouse.pressed ? 20 : sMouse.containsMouse ? 18 : 15
                    width: kSize; height: kSize; radius: kSize / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, (parent.width - 15) * fs.value - (kSize - 15) / 2))
                    color: Qt.lighter(win.uiAccent, 1.55)
                    border.width: 2
                    border.color: win.uiAccent
                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                    Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                }
                MouseArea {
                    id: sMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    function apply(mx) {
                        const f = Math.max(0, Math.min(1, (mx - 4) / Math.max(1, track.width)))
                        sCard.moved(sCard.minVal + f * (sCard.maxVal - sCard.minVal))
                    }
                    onPressed: m => { win.activeSlider = sCard.sliderId; apply(m.x) }
                    onPositionChanged: m => { if (pressed) apply(m.x) }
                    onReleased: {
                        if (win.activeSlider === sCard.sliderId) win.activeSlider = ""
                        sCard.committed(sCard.value)
                    }
                    onCanceled: if (win.activeSlider === sCard.sliderId) win.activeSlider = ""
                }
            }

            Rectangle {
                width: 68; height: 30; radius: 8
                color: win.alpha(win.uiText, 0.06)
                border.width: 1; border.color: win.alpha(win.uiText, 0.08)
                Text { anchors.centerIn: parent; text: sCard.readout; font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText }
            }
        }
    }

    // ── Full-Window Card (exact gentoolarp-shell glassThin gradient on FloatingWindow!) ──
    Rectangle {
        id: card
        anchors.fill: parent
        clip: true
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: win.previewing
                    ? win.alpha(win.uiBgTint, 0.12)
                    : win.mix(win.uiGlassThin, win.alpha(win.uiAccentDeep, 0.5), 0.35)
            }
            GradientStop {
                position: 0.55
                color: win.previewing
                    ? win.alpha(win.uiBgTint, 0.10)
                    : win.uiGlassThin
            }
        }

        Keys.onEscapePressed: win.cancelAndClose()

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ── Left Sidebar (exact SettingsUi.panel + glowing gear badge) ──
            Rectangle {
                Layout.preferredWidth: 224
                Layout.fillHeight: true
                color: win.uiPanel
                border.width: 1
                border.color: win.alpha(win.uiText, 0.07)
                opacity: win.previewing ? 0.14 : 1.0
                Behavior on opacity { NumberAnimation { duration: 150 } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 6

                    // Glowing gear badge + Settings title
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 16
                        spacing: 12

                        Item {
                            width: 36; height: 36
                            Spring { id: cogSpin; omega: 9; zeta: 0.6; target: 0 }
                            Rectangle {
                                anchors.fill: parent; radius: 11
                                color: win.uiAccent; opacity: 0.55
                                layer.enabled: true
                                layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 24 }
                            }
                            Rectangle {
                                anchors.fill: parent; radius: 11
                                gradient: Gradient {
                                    GradientStop { position: 0; color: win.uiAccent }
                                    GradientStop { position: 1; color: win.uiAccentDeep }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "\uF013"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 16
                                    color: Qt.darker(win.uiAccent, 3.2)
                                    rotation: cogSpin.value
                                }
                            }
                        }
                        Text { text: "Settings"; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.DemiBold; color: win.uiText }
                    }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: tabCol.implicitHeight

                        // Gliding spring highlight behind the current tab (exact gentoolarp-shell hiY)
                        Spring { id: hiY; omega: 20; zeta: 0.82; target: win.tab * 46 }
                        Component.onCompleted: hiY.snap()

                        Rectangle {
                            width: parent.width
                            height: 40
                            radius: 10
                            y: hiY.value
                            color: win.alpha(win.uiAccent, 0.16)
                            border.width: 1
                            border.color: win.alpha(win.uiAccent, 0.4)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                shadowEnabled: true
                                shadowColor: win.uiAccent
                                shadowBlur: 0.7
                                shadowOpacity: 0.45
                                shadowHorizontalOffset: 0
                                shadowVerticalOffset: 0
                            }
                        }

                        Column {
                            id: tabCol
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: [
                                    { glyph: "\uF0C9", name: "Shell" },
                                    { glyph: "\uF1FC", name: "Themes" },
                                    { glyph: "\uF0EB", name: "Appearance" },
                                    { glyph: "\uF009", name: "Windows" },
                                    { glyph: "\uF108", name: "Display" },
                                    { glyph: "\uF0AD", name: "System" }
                                ]
                                Rectangle {
                                    required property int index
                                    required property var modelData
                                    readonly property bool active: win.tab === index
                                    width: parent.width
                                    height: 40
                                    radius: 10
                                    color: (!active && tm.containsMouse) ? win.alpha(win.uiText, 0.06) : "transparent"
                                    scale: tm.pressed ? 0.97 : tm.containsMouse ? 1.03 : 1.0
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        spacing: 12
                                        Text {
                                            text: modelData.glyph
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 14
                                            color: active ? win.uiAccent : win.uiTextDim
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: active ? Font.DemiBold : Font.Normal
                                            color: active ? win.uiText : win.uiTextDim
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                        }
                                    }
                                    MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.switchTab(index) }
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 36; radius: 10
                        color: rm.containsMouse ? win.alpha(win.uiText, 0.12) : win.alpha(win.uiText, 0.05)
                        border.width: 1; border.color: win.alpha(win.uiText, 0.07)
                        Text { anchors.centerIn: parent; text: "Reset Defaults"; font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText }
                        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetAll() }
                    }
                }
            }

            // ── Right Content Pane ──
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 24
                spacing: 12

                ParallelAnimation {
                    id: tabAnim
                    NumberAnimation { target: titleSlide; property: "y"; from: win.tabDir * 12; to: 0; duration: 240; easing.type: Easing.OutCubic }
                    NumberAnimation { target: tabTitle; property: "animOpacity"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
                    NumberAnimation { target: bodySlide; property: "y"; from: win.tabDir * 24; to: 0; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: bodyCol; property: "opacity"; from: 0.0; to: 1.0; duration: 210; easing.type: Easing.OutCubic }
                    NumberAnimation { target: bodyCol; property: "scale"; from: 0.985; to: 1.0; duration: 260; easing.type: Easing.OutCubic }
                }

                Text {
                    id: tabTitle
                    property real animOpacity: 1.0
                    text: ["Shell", "Themes", "Appearance", "Windows", "Display", "System"][win.tab]
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    color: win.uiText
                    opacity: (win.previewing ? 0.16 : 1.0) * animOpacity
                    transform: Translate { id: titleSlide; y: 0 }
                }

                Flickable {
                    id: contentFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: bodyCol.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: bodyCol
                        width: parent.width
                        spacing: 10
                        transformOrigin: Item.Top
                        transform: Translate { id: bodySlide; y: 0 }

                        // ── SHELL / BAR TAB ──
                        ColumnLayout {
                            visible: win.tab === 0
                            Layout.fillWidth: true
                            spacing: 10

                            CardRow {
                                Text { Layout.fillWidth: true; text: "Setup wizard"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                Rectangle {
                                    width: 72; height: 30; radius: 15
                                    color: owm.containsMouse ? win.alpha(win.uiText, 0.16) : win.alpha(win.uiText, 0.08)
                                    Text { anchors.centerIn: parent; text: "Open"; font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText }
                                    MouseArea { id: owm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.cancelAndClose(); win.openSetupWizard() } }
                                }
                            }

                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Customize bar layout"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: "Drag & rearrange widgets live (Night Light, Brightness, Timer, RAM, Lock & more)"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                Rectangle {
                                    width: 96; height: 32; radius: 16
                                    color: cbm.containsMouse ? win.uiAccent : win.alpha(win.uiAccent, 0.28)
                                    border.width: 1; border.color: win.alpha(win.uiAccent, 0.65)
                                    scale: cbm.pressed ? 0.92 : cbm.containsMouse ? 1.06 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Text {
                                        anchors.centerIn: parent; text: "Customize"
                                        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: cbm.containsMouse ? Qt.darker(win.uiAccent, 3.2) : win.uiText
                                    }
                                    MouseArea {
                                        id: cbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: { win.cancelAndClose(); win.openBarCustomizer() }
                                    }
                                }
                            }

                            SectionHead { text: "BAR" }

                            SliderCard {
                                sliderId: "scale"
                                label: "Bar Scale"
                                desc: "Live preview on top bar"
                                value: Config.scaleOffset
                                minVal: 0.75; maxVal: 1.4
                                readout: Math.round(Config.scaleOffset * 100) + "%"
                                onMoved: v => Config.preview("scaleOffset", Math.round(v * 20) / 20)
                            }
                            SliderCard {
                                sliderId: "opacity"
                                label: "Bar Opacity"
                                desc: "Frosted glass transparency"
                                value: Config.barOpacity
                                minVal: 0; maxVal: 1
                                readout: Math.round(Config.barOpacity * 100) + "%"
                                onMoved: v => Config.preview("barOpacity", Math.round(v * 100) / 100)
                            }
                            CardRow {
                                unavailable: !Deps.hasBlurBackend
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Bar Blur"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: Deps.hasBlurBackend ? "Blur behind the solid-color bar" : "Install mmsg to use"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                PillToggle {
                                    checked: Config.barBlur
                                    onToggled: {
                                        const next = !Config.barBlur
                                        Config.preview("barBlur", next)
                                        Compositor.applyBlur(undefined, undefined, undefined, undefined, next)
                                    }
                                }
                            }
                            SliderCard {
                                sliderId: "widgetSpacing"
                                label: "Widget Gap"
                                desc: "Space between bar sections"
                                value: Config.widgetSpacing
                                minVal: 4; maxVal: 32
                                readout: Config.widgetSpacing + " px"
                                onMoved: v => Config.preview("widgetSpacing", Math.round(v))
                            }
                            SliderCard {
                                sliderId: "iconGap"
                                label: "Icon Gap"
                                desc: "Space between icon and text"
                                value: Config.iconGap
                                minVal: 2; maxVal: 16
                                readout: Config.iconGap + " px"
                                onMoved: v => Config.preview("iconGap", Math.round(v))
                            }
                            SliderCard {
                                sliderId: "workspaces"
                                label: "Workspaces"
                                desc: "Number of pill dots"
                                value: Config.workspaces
                                minVal: 1; maxVal: 10
                                readout: String(Config.workspaces)
                                onMoved: v => Config.preview("workspaces", Math.round(v))
                            }
                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Workspace style"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: "Default pills or active app icon + number"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                SegChoice {
                                    options: [{ value: "pills", label: "Pills" }, { value: "active-icon", label: "Active Icon" }]
                                    value: Config.workspaceStyle
                                    onPicked: v => Config.preview("workspaceStyle", v)
                                }
                            }
                            SliderCard {
                                sliderId: "radius"
                                label: "Bar Radius"
                                desc: "Rounded corners at rest"
                                value: Config.barRadius
                                minVal: 0; maxVal: 16
                                readout: Config.barRadius + " px"
                                onMoved: v => Config.preview("barRadius", Math.round(v))
                            }
                            SliderCard {
                                sliderId: "marginTop"
                                label: "Bar Top Margin"
                                desc: "Gap above bar (float off top)"
                                value: Config.barMarginTop
                                minVal: 0; maxVal: 24
                                readout: Config.barMarginTop + " px"
                                onMoved: v => Config.preview("barMarginTop", Math.round(v))
                            }
                            SliderCard {
                                sliderId: "marginBottom"
                                label: "Bar Bottom Margin"
                                desc: "Gap below bar before windows"
                                value: Config.barMarginBottom
                                minVal: 0; maxVal: 24
                                readout: Config.barMarginBottom + " px"
                                onMoved: v => Config.preview("barMarginBottom", Math.round(v))
                            }
                            SliderCard {
                                sliderId: "marginX"
                                label: "Bar Side Margin"
                                desc: "Left & right inset when floating"
                                value: Config.barMarginX
                                minVal: 0; maxVal: 32
                                readout: Config.barMarginX + " px"
                                onMoved: v => Config.preview("barMarginX", Math.round(v))
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "24-hour clock"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                PillToggle { checked: Config.clock24h; onToggled: Config.preview("clock24h", !Config.clock24h) }
                            }
                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Custom time format"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: [
                                                { label: "Auto", fmt: "" },
                                                { label: "h:mm:ss AP", fmt: "h:mm:ss AP" },
                                                { label: "HH:mm", fmt: "HH:mm" },
                                                { label: "HH:mm:ss", fmt: "HH:mm:ss" }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool sel: Config.timeFormat === modelData.fmt
                                                width: stpL.implicitWidth + 12; height: 22; radius: 11
                                                color: sel ? win.alpha(win.uiAccent, 0.34) : win.alpha(win.uiText, 0.08)
                                                border.width: 1; border.color: sel ? win.uiAccent : "transparent"
                                                Text { id: stpL; anchors.centerIn: parent; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 10; color: sel ? win.uiText : win.uiTextDim }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.preview("timeFormat", modelData.fmt) }
                                            }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 32; radius: 9
                                        color: win.alpha(win.uiText, 0.06)
                                        border.width: 1; border.color: sTimeIn.activeFocus ? win.uiAccent : win.alpha(win.uiText, 0.12)
                                        TextInput {
                                            id: sTimeIn
                                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                            verticalAlignment: Text.AlignVCenter
                                            font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText
                                            selectionColor: win.uiAccent
                                            text: Config.timeFormat
                                            onTextEdited: Config.preview("timeFormat", text)
                                        }
                                        Text {
                                            visible: sTimeIn.text === ""
                                            anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10
                                            text: "Leave blank for default (Qt format: h, HH, mm, ss, AP)"
                                            font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim; opacity: 0.65
                                        }
                                    }
                                }
                            }
                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Custom date format"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: [
                                                { label: "Auto", fmt: "" },
                                                { label: "ddd, MMM d", fmt: "ddd, MMM d" },
                                                { label: "MM/dd/yyyy", fmt: "MM/dd/yyyy" },
                                                { label: "yyyy-MM-dd", fmt: "yyyy-MM-dd" }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool sel: Config.dateFormat === modelData.fmt
                                                width: sdpL.implicitWidth + 12; height: 22; radius: 11
                                                color: sel ? win.alpha(win.uiAccent, 0.34) : win.alpha(win.uiText, 0.08)
                                                border.width: 1; border.color: sel ? win.uiAccent : "transparent"
                                                Text { id: sdpL; anchors.centerIn: parent; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 10; color: sel ? win.uiText : win.uiTextDim }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.preview("dateFormat", modelData.fmt) }
                                            }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 32; radius: 9
                                        color: win.alpha(win.uiText, 0.06)
                                        border.width: 1; border.color: sDateIn.activeFocus ? win.uiAccent : win.alpha(win.uiText, 0.12)
                                        TextInput {
                                            id: sDateIn
                                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                            verticalAlignment: Text.AlignVCenter
                                            font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText
                                            selectionColor: win.uiAccent
                                            text: Config.dateFormat
                                            onTextEdited: Config.preview("dateFormat", text)
                                        }
                                        Text {
                                            visible: sDateIn.text === ""
                                            anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10
                                            text: "Leave blank for default (Qt format: ddd/dddd, MMM/MMMM, d, yyyy)"
                                            font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim; opacity: 0.65
                                        }
                                    }
                                }
                            }
                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Button hover effect"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: "Springy highlight & scale-up on bar buttons"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                PillToggle { checked: Config.hoverEffect; onToggled: Config.preview("hoverEffect", !Config.hoverEffect) }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Show CPU cat"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                PillToggle { checked: Config.showCat; onToggled: Config.preview("showCat", !Config.showCat) }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Show media scroller"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                PillToggle { checked: Config.showMedia; onToggled: Config.preview("showMedia", !Config.showMedia) }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Show battery"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                PillToggle { checked: Config.showBattery; onToggled: Config.preview("showBattery", !Config.showBattery) }
                            }
                        }

                        // ── THEMES TAB ──
                        ColumnLayout {
                            visible: win.tab === 1
                            Layout.fillWidth: true
                            spacing: 12

                            CardRow {
                                visible: !Deps.hasWallpaperBackend
                                unavailable: true
                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: "Wallpapers unavailable — install mpvpaper, awww, swaybg, or qt6-multimedia to use"
                                    font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText
                                }
                            }

                            CardRow {
                                visible: Deps.hasWallpaperBackend && !Deps.hasVideoWallpaperBackend
                                unavailable: true
                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: "Video wallpapers disabled — install mpvpaper or qt6-multimedia to play videos"
                                    font.family: Theme.fontFamily; font.pixelSize: 11; color: win.uiText
                                }
                            }

                            CardRow {
                                visible: !Deps.hasFfmpeg
                                unavailable: true
                                Text {
                                    Layout.fillWidth: true
                                    text: "Auto color matching & video thumbnails — install ffmpeg to use"
                                    font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText
                                }
                            }

                            Text {
                                visible: win.wallStatus !== ""
                                text: win.wallStatus
                                font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiAccent
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 3
                                rowSpacing: 12
                                columnSpacing: 12
                                enabled: Deps.hasWallpaperBackend
                                opacity: Deps.hasWallpaperBackend ? 1.0 : 0.42

                                Repeater {
                                    model: win.wallpapers
                                    Rectangle {
                                        required property var modelData
                                        readonly property bool selected: win.currentWall === modelData.path
                                        readonly property bool videoUnsupported: modelData.video && !Deps.hasVideoWallpaperBackend
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 118
                                        radius: 14
                                        clip: true
                                        enabled: !videoUnsupported
                                        opacity: videoUnsupported ? 0.42 : 1.0
                                        color: win.uiGlass
                                        border.width: selected ? 2 : 1
                                        border.color: selected ? win.uiAccent : win.alpha(win.uiText, 0.12)

                                        Image {
                                            id: thumbImg
                                            anchors.fill: parent
                                            source: modelData.thumb ? ("file://" + modelData.thumb) : ""
                                            sourceSize.width: 360
                                            sourceSize.height: 220
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: true
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: thumbImg.status !== Image.Ready && modelData.video
                                            text: "\uF03D"
                                            font.family: Theme.fontFamily; font.pixelSize: 28; color: win.uiAccent
                                        }

                                        Rectangle {
                                            visible: modelData.video
                                            anchors.top: parent.top; anchors.right: parent.right
                                            anchors.margins: 6
                                            width: 44; height: 18; radius: 5
                                            color: Qt.rgba(0, 0, 0, 0.65)
                                            Text { anchors.centerIn: parent; text: "VIDEO"; font.family: Theme.fontFamily; font.pixelSize: 9; color: win.uiAccent }
                                        }

                                        Rectangle {
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                            height: 30
                                            color: Qt.rgba(0, 0, 0, 0.52)
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                                text: modelData.name
                                                font.family: Theme.fontFamily; font.pixelSize: 11; color: "#ffffff"
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.applyWallpaper(modelData.path) }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 118
                                    radius: 14
                                    color: addCardMouse.containsMouse ? win.alpha(win.uiText, 0.1) : win.uiGlass
                                    border.width: 1
                                    border.color: win.alpha(win.uiText, 0.16)

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "+"; font.family: Theme.fontFamily; font.pixelSize: 26; color: win.uiAccent }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Your own"; font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText }
                                    }
                                    MouseArea { id: addCardMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wallFileDialog.open() }
                                }
                            }
                        }

                        // ── APPEARANCE TAB ──
                        ColumnLayout {
                            visible: win.tab === 2
                            Layout.fillWidth: true
                            spacing: 10

                            SectionHead { text: "BLUR" }

                            CardRow {
                                unavailable: !Deps.hasBlurBackend
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Blur behind windows"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: Deps.hasBlurBackend ? "Compositor frosted glass blur" : "Install mmsg to use"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                PillToggle {
                                    checked: Config.blurEnabled
                                    onToggled: {
                                        const next = !Config.blurEnabled
                                        Config.preview("blurEnabled", next)
                                        Compositor.applyBlur(next, undefined, undefined, undefined, undefined)
                                    }
                                }
                            }
                            SliderCard {
                                unavailable: !Deps.hasBlurBackend
                                sliderId: "blurSize"
                                label: "Blur Size"
                                desc: Deps.hasBlurBackend ? "Radius (default 8)" : "Install mmsg to use"
                                value: Config.blurSize
                                minVal: 1; maxVal: 20
                                readout: String(Config.blurSize)
                                onMoved: v => {
                                    const n = Math.round(v)
                                    Config.preview("blurSize", n)
                                    Compositor.applyBlur(undefined, n, undefined, undefined, undefined)
                                }
                            }
                            SliderCard {
                                unavailable: !Deps.hasBlurBackend
                                sliderId: "blurPasses"
                                label: "Blur Passes"
                                desc: Deps.hasBlurBackend ? "Smoothness (default 4)" : "Install mmsg to use"
                                value: Config.blurPasses
                                minVal: 1; maxVal: 6
                                readout: String(Config.blurPasses)
                                onMoved: v => {
                                    const n = Math.round(v)
                                    Config.preview("blurPasses", n)
                                    Compositor.applyBlur(undefined, undefined, n, undefined, undefined)
                                }
                            }
                            SliderCard {
                                unavailable: !Deps.hasBlurBackend
                                sliderId: "blurVibrancy"
                                label: "Vibrancy"
                                desc: Deps.hasBlurBackend ? "Color boost through glass" : "Install mmsg to use"
                                value: Config.blurVibrancy
                                minVal: 0; maxVal: 1
                                readout: Math.round(Config.blurVibrancy * 100) + "%"
                                onMoved: v => {
                                    const n = Math.round(v * 100) / 100
                                    Config.preview("blurVibrancy", n)
                                    Compositor.applyBlur(undefined, undefined, undefined, n, undefined)
                                }
                            }
                            SliderCard {
                                sliderId: "panelOpacity"
                                label: "Panel Opacity"
                                desc: "Transparency of popups & panels"
                                value: Config.panelOpacity
                                minVal: 0.2; maxVal: 1
                                readout: Math.round(Config.panelOpacity * 100) + "%"
                                onMoved: v => Config.preview("panelOpacity", Math.round(v * 100) / 100)
                            }

                            SectionHead { text: "CURSOR" }

                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Text { text: "Cursor Theme"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: win.cursorThemes
                                            Rectangle {
                                                required property string modelData
                                                readonly property bool active: Config.cursorTheme === modelData
                                                width: ctLbl.implicitWidth + 18
                                                height: 26
                                                radius: 13
                                                color: active ? win.uiAccent : (ctm.containsMouse ? win.alpha(win.uiText, 0.12) : win.alpha(win.uiText, 0.06))
                                                Text {
                                                    id: ctLbl
                                                    anchors.centerIn: parent
                                                    text: modelData
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 11
                                                    font.weight: active ? Font.DemiBold : Font.Normal
                                                    color: active ? Qt.darker(win.uiAccent, 3.2) : win.uiTextDim
                                                }
                                                MouseArea {
                                                    id: ctm
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        Config.preview("cursorTheme", modelData)
                                                        Compositor.setCursor(modelData, Config.cursorSize)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SliderCard {
                                sliderId: "cursorSize"
                                label: "Cursor Size"
                                desc: "Pointer size in pixels"
                                value: Config.cursorSize
                                minVal: 16; maxVal: 48
                                readout: Config.cursorSize + " px"
                                onMoved: v => {
                                    const n = Math.round(v)
                                    Config.preview("cursorSize", n)
                                    Compositor.setCursor(Config.cursorTheme, n)
                                }
                            }

                            SectionHead { text: "POWER ANIMATION" }

                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Shutdown & Restart Style"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: "Plays on Power off, Restart, and Log out (Esc cancels early)"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                SegChoice {
                                    options: [
                                        { value: "crt", label: "CRT Off" },
                                        { value: "fade", label: "Fade" },
                                        { value: "off", label: "None" }
                                    ]
                                    value: Config.powerAnimation
                                    onPicked: v => Config.preview("powerAnimation", v)
                                }
                            }

                            SliderCard {
                                sliderId: "powerAnimSpeed"
                                label: "Animation Speed"
                                desc: "Slow dramatic (0.5x) to snappy (2.0x)"
                                value: Config.powerAnimSpeed
                                minVal: 0.5; maxVal: 2.0
                                readout: Config.powerAnimSpeed.toFixed(1) + "x"
                                onMoved: v => Config.preview("powerAnimSpeed", Math.round(v * 10) / 10)
                            }

                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Preview Power Animation"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: "Safe dry-run — won't shut down your system"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                Rectangle {
                                    width: 88; height: 32; radius: 16
                                    color: pvm.containsMouse ? win.uiAccent : win.alpha(win.uiAccent, 0.25)
                                    border.width: 1; border.color: win.alpha(win.uiAccent, 0.6)
                                    scale: pvm.pressed ? 0.92 : pvm.containsMouse ? 1.06 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: "\uF04B Preview"
                                        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                                        color: pvm.containsMouse ? Qt.darker(win.uiAccent, 3.2) : win.uiText
                                    }
                                    MouseArea {
                                        id: pvm
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: win.previewPowerAnimation(Config.powerAnimation)
                                    }
                                }
                            }
                        }

                        // ── WINDOWS TAB (matching your screenshot!) ──
                        ColumnLayout {
                            visible: win.tab === 3
                            Layout.fillWidth: true
                            spacing: 10

                            SectionHead { text: "TILING" }

                            CardRow {
                                unavailable: !Deps.hasWindowControls
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Layout"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                    Text { visible: !Deps.hasWindowControls; text: "Install mmsg to use"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                SegChoice {
                                    options: [{ value: "dwindle", label: "Dwindle" }, { value: "master", label: "Master" }, { value: "scrolling", label: "Scrolling" }]
                                    value: win.currentLayout
                                    onPicked: v => {
                                        win.currentLayout = v
                                        Compositor.setLayout(v)
                                    }
                                }
                            }

                            SectionHead { text: "FOCUS" }

                            CardRow {
                                unavailable: !Deps.hasWindowControls
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Focus follows mouse"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                    Text { visible: !Deps.hasWindowControls; text: "Install mmsg to use"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                SegChoice {
                                    options: [{ value: 0, label: "Off" }, { value: 1, label: "Always" }, { value: 2, label: "On click" }]
                                    value: win.followMouse
                                    onPicked: v => {
                                        win.followMouse = v
                                        Compositor.setFollowMouse(v)
                                    }
                                }
                            }
                        }

                        // ── DISPLAY TAB ──
                        ColumnLayout {
                            visible: win.tab === 4
                            Layout.fillWidth: true
                            spacing: 10

                            SectionHead { text: "DPI & SCALING" }

                            SliderCard {
                                unavailable: !Deps.hasGsettings
                                sliderId: "dpi"
                                label: "DPI"
                                desc: Deps.hasGsettings ? "Font & UI DPI (96 = 100%)" : "Install gsettings (glib2) to use"
                                value: Config.dpi
                                minVal: 72; maxVal: 240
                                readout: Config.dpi + " DPI"
                                onMoved: v => {
                                    const n = Math.round(v / 4) * 4
                                    Config.preview("dpi", n)
                                    Compositor.setDpi(n)
                                }
                            }

                            SectionHead { text: "NIGHT LIGHT" }

                            CardRow {
                                unavailable: !Deps.hasNightLight
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Night Light"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: win.uiText }
                                    Text { text: Deps.hasNightLight ? "Warm screen tint to reduce blue light" : ("Install " + Deps.nightLightPkg + " to use"); font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                                PillToggle {
                                    checked: Config.nightLight
                                    onToggled: {
                                        const next = !Config.nightLight
                                        Config.preview("nightLight", next)
                                        Compositor.applyNightLight(next, Config.nightLightTemp)
                                    }
                                }
                            }

                            SliderCard {
                                unavailable: !Deps.hasNightLight
                                sliderId: "nightLightTemp"
                                label: "Color Temperature"
                                desc: Deps.hasNightLight ? "Warm (2500K) to Neutral (6500K)" : ("Install " + Deps.nightLightPkg + " to use")
                                value: Config.nightLightTemp
                                minVal: 2500; maxVal: 6500
                                readout: Config.nightLightTemp + " K"
                                onMoved: v => {
                                    const n = Math.round(v / 100) * 100
                                    if (n === Config.nightLightTemp) return
                                    Config.preview("nightLightTemp", n)
                                    if (Config.nightLight) Compositor.applyNightLight(true, n)
                                }
                            }

                            SectionHead { text: "SCREENS" }

                            CardRow {
                                visible: !Deps.hasDisplayScale
                                unavailable: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Display Scaling"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                    Text { text: "Install wlr-randr to use"; font.family: Theme.fontFamily; font.pixelSize: 10; color: win.uiTextDim }
                                }
                            }

                            Repeater {
                                model: win.monitors
                                ColumnLayout {
                                    id: monGroup
                                    required property var modelData
                                    property real pendingScale: {
                                        const saved = (Config.monitorScales || ({}))[modelData.name]
                                        return saved ? Number(saved) : (Math.round((modelData.scale || 1.0) * 20) / 20)
                                    }
                                    Layout.fillWidth: true
                                    spacing: 6

                                    SliderCard {
                                        sliderId: "monScale_" + monGroup.modelData.name
                                        label: monGroup.modelData.name + " Scale"
                                        desc: monGroup.modelData.width + "×" + monGroup.modelData.height + " @ " + Math.round(monGroup.modelData.refreshRate) + " Hz"
                                        value: monGroup.pendingScale
                                        minVal: 0.5; maxVal: 2.5
                                        readout: Math.round(monGroup.pendingScale * 100) + "%"
                                        onMoved: v => {
                                            monGroup.pendingScale = Math.round(v * 20) / 20
                                        }
                                        onCommitted: v => {
                                            const s = Math.round(monGroup.pendingScale * 20) / 20
                                            const next = Object.assign({}, Config.monitorScales || ({}))
                                            next[monGroup.modelData.name] = s
                                            Config.preview("monitorScales", next)
                                            Compositor.setMonitorScale(monGroup.modelData.name, s)
                                            scanMonitors.running = true
                                        }
                                    }
                                }
                            }
                        }

                        // ── SYSTEM TAB ──
                        ColumnLayout {
                            visible: win.tab === 5
                            Layout.fillWidth: true
                            spacing: 10

                            SliderCard {
                                sliderId: "sysVol"
                                label: "Volume"
                                value: win.volume / 100
                                minVal: 0; maxVal: 1
                                readout: win.muted ? "Mute" : win.volume + "%"
                                onMoved: v => win.volumeChangedByUser(v)
                            }
                            CardRow {
                                unavailable: !Deps.hasNmcli
                                Text { Layout.fillWidth: true; text: "Wi-Fi"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                Text { text: !Deps.hasNmcli ? "Install networkmanager (nmcli) to use" : (win.wifi.connected ? win.wifi.ssid + " (" + win.wifi.signal + "%)" : "Disconnected"); font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiTextDim }
                            }
                            CardRow {
                                unavailable: !Deps.hasMullvad
                                Text { Layout.fillWidth: true; text: "Mullvad VPN"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                                Text {
                                    text: !Deps.hasMullvad ? "Install mullvad-vpn to use" : (win.wifi.vpnConnected ? ("Connected" + (win.wifi.vpnRelay ? " · " + win.wifi.vpnRelay : "")) : "Disconnected")
                                    font.family: Theme.fontFamily; font.pixelSize: 12
                                    color: (Deps.hasMullvad && win.wifi.vpnConnected) ? Theme.colors.good : win.uiTextDim
                                }
                            }
                        }
                    }
                }

                // Footer
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    opacity: win.previewing ? 0.14 : 1.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Text {
                        Layout.fillWidth: true
                        text: Config.hasTrial ? "Unsaved changes — click Save to keep" : ""
                        font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.warn
                    }

                    Rectangle {
                        width: 96; height: 36; radius: 10
                        color: cm.containsMouse ? win.alpha(win.uiText, 0.14) : win.alpha(win.uiText, 0.07)
                        Text { anchors.centerIn: parent; text: Config.hasTrial ? "Cancel" : "Close"; font.family: Theme.fontFamily; font.pixelSize: 13; color: win.uiText }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cancelAndClose() }
                    }

                    Rectangle {
                        width: 96; height: 36; radius: 10
                        color: Config.hasTrial ? win.uiAccent : win.alpha(win.uiText, 0.08)
                        opacity: Config.hasTrial ? 1.0 : 0.45
                        Text { anchors.centerIn: parent; text: "Save"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; color: Config.hasTrial ? Qt.darker(win.uiAccent, 3.2) : win.uiTextDim }
                        MouseArea { anchors.fill: parent; enabled: Config.hasTrial; cursorShape: Qt.PointingHandCursor; onClicked: win.saveAndClose() }
                    }
                }
            }
        }
    }
}
