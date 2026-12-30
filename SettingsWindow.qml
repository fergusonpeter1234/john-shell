import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Full-size centered floating frosted-glass Settings window modeled after gentoolarp-shell's
// Settings screenshots: sidebar tabs, card rows, pill toggles, thumbnail theme grid,
// live bar preview on slider drag, Save / Cancel / Reset.
PanelWindow {
    id: win

    required property var wifi
    property int volume: 0
    property bool muted: false
    property bool opened: false
    property int tab: 0                 // 0: Bar, 1: Themes, 2: Appearance, 3: Display, 4: System
    property string activeSlider: ""
    readonly property bool previewing: activeSlider !== ""

    property var wallpapers: []
    property string currentWall: ""
    property var monitors: []

    signal wallpaperPicked(string path)
    signal volumeChangedByUser(real value)
    signal muteToggled()
    signal dismissed()

    function open(initialTab) {
        if (initialTab !== undefined) tab = initialTab
        activeSlider = ""
        opened = true
        scanWalls.running = true
        scanMonitors.running = true
        card.forceActiveFocus()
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

    visible: opened || fade.running
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.namespace: "quickshell-lite-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Explicit Wayland blur region matching gentoolarp-shell's floating Settings window
    Region { id: winBlurReg; item: card }
    BackgroundEffect.blurRegion: (opened && Config.blurEnabled) ? winBlurReg : null

    property bool showAddBox: false
    property string addPathText: ""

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

    // Click outside card to cancel & close
    MouseArea {
        anchors.fill: parent
        onPressed: win.cancelAndClose()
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
                const p = parts[0]
                const thumb = parts[1]
                const isVid = parts[2] === "1"
                list.push({
                    path: p,
                    thumb: thumb,
                    name: p.split("/").pop().replace(/\.[^.]+$/, "").replace(/[-_]+/g, " "),
                    video: isVid
                })
            }
            win.wallpapers = list
        }
    }

    Process {
        id: addWallProc
        onExited: code => {
            if (code === 0) {
                win.showAddBox = false
                win.addPathText = ""
                scanWalls.running = true
                win.wallStatus = "Added & applied!"
            } else {
                win.wallStatus = "Could not add that file path"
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
            "qs -p \"$HOME/.config/quickshell-lite/wallpaper.qml\" ipc call wallpaper open \"$dest\" >/dev/null 2>&1 || true; " +
            "python3 \"$HOME/.config/quickshell-lite/scripts/palette.py\" \"$dest\" >/dev/null 2>&1",
            "addwp", clean
        ]
        addWallProc.running = true
    }

    Process {
        id: scanMonitors
        command: ["hyprctl", "monitors", "-j"]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => scanMonitors.buf += d }
        onStarted: buf = ""
        onExited: {
            try { win.monitors = JSON.parse(buf || "[]") } catch (e) { win.monitors = [] }
        }
    }

    Process {
        id: applyWallProc
        onExited: code => { if (code === 0) wallStatus = "Theme matched!" }
    }
    property string wallStatus: ""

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

    // ── Reusable gentoolarp-shell styled controls ──
    component CardRow: Rectangle {
        default property alias content: rowInner.data
        property bool dimmed: win.previewing
        Layout.fillWidth: true
        implicitHeight: Math.max(54, rowInner.implicitHeight + 24)
        radius: 12
        color: Qt.rgba(0, 0, 0, 0.24)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        opacity: dimmed ? 0.16 : 1.0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        RowLayout {
            id: rowInner
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 14
        }
    }

    component PillToggle: Rectangle {
        property bool checked: false
        signal toggled()
        implicitWidth: 46
        implicitHeight: 26
        radius: 13
        color: checked ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.16)
        Behavior on color { ColorAnimation { duration: 160 } }

        Rectangle {
            width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            x: checked ? parent.width - width - 3 : 3
            color: checked ? Theme.colors.accentText : Theme.colors.fg
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: toggled() }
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
        readonly property bool isActive: win.activeSlider === sliderId
        signal moved(real v)

        Layout.fillWidth: true
        implicitHeight: 58
        radius: 12
        color: isActive ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.24)
        border.width: 1
        border.color: isActive ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.08)
        opacity: (win.previewing && !isActive) ? 0.14 : 1.0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 16

            ColumnLayout {
                Layout.preferredWidth: 190
                spacing: 1
                Text { text: sCard.label; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.colors.fg }
                Text { visible: sCard.desc !== ""; text: sCard.desc; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.colors.muted }
            }

            Item {
                id: track
                Layout.fillWidth: true
                height: 26
                readonly property real frac: Math.max(0, Math.min(1, (sCard.value - sCard.minVal) / Math.max(0.0001, sCard.maxVal - sCard.minVal)))

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 6; radius: 3
                    color: Qt.rgba(1, 1, 1, 0.16)
                    Rectangle { width: parent.width * track.frac; height: parent.height; radius: 3; color: Theme.colors.accent }
                }
                Rectangle {
                    width: 16; height: 16; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * track.frac - width / 2))
                    color: Theme.colors.fg
                    scale: sMouse.pressed ? 1.22 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }
                }
                MouseArea {
                    id: sMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function apply(mx) {
                        const f = Math.max(0, Math.min(1, mx / Math.max(1, width)))
                        sCard.moved(sCard.minVal + f * (sCard.maxVal - sCard.minVal))
                    }
                    onPressed: m => { win.activeSlider = sCard.sliderId; apply(m.x) }
                    onPositionChanged: m => { if (pressed) apply(m.x) }
                    onReleased: if (win.activeSlider === sCard.sliderId) win.activeSlider = ""
                    onCanceled: if (win.activeSlider === sCard.sliderId) win.activeSlider = ""
                }
            }

            Rectangle {
                width: 68; height: 32; radius: 8
                color: Qt.rgba(0, 0, 0, 0.28)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.1)
                Text { anchors.centerIn: parent; text: sCard.readout; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.fg }
            }
        }
    }

    // ── Centered Floating Window Card ──
    Rectangle {
        id: card
        width: Math.min(win.width - 64, 960)
        height: Math.min(win.height - 96, 640)
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 16
        radius: 18
        clip: true
        color: {
            const c = Qt.color(Theme.colors.bg)
            const op = win.previewing ? 0.14 : Math.max(0.58, Config.panelOpacity)
            return Qt.rgba(c.r, c.g, c.b, op)
        }
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, win.previewing ? 0.06 : 0.16)
        opacity: win.opened ? 1.0 : 0.0
        scale: win.opened ? 1.0 : 0.96

        Behavior on opacity { NumberAnimation { id: fade; duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 160 } }

        Keys.onEscapePressed: win.cancelAndClose()

        // Swallow clicks inside the window
        MouseArea { anchors.fill: parent }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ── Left Sidebar ──
            Rectangle {
                Layout.preferredWidth: 224
                Layout.fillHeight: true
                color: Qt.rgba(0, 0, 0, 0.22)
                opacity: win.previewing ? 0.15 : 1.0
                Behavior on opacity { NumberAnimation { duration: 150 } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 6

                    // Title badge
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 14
                        spacing: 12

                        Rectangle {
                            width: 34; height: 34; radius: 10
                            color: Theme.colors.accent
                            Text { anchors.centerIn: parent; text: "\uF013"; font.family: Theme.fontFamily; font.pixelSize: 16; color: Theme.colors.accentText }
                        }
                        Text { text: "Settings"; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.DemiBold; color: Theme.colors.fg }
                    }

                    Repeater {
                        model: [
                            { glyph: "\uF0C9", name: "Bar" },
                            { glyph: "\uF1FC", name: "Themes" },
                            { glyph: "\uF0EB", name: "Appearance" },
                            { glyph: "\uF108", name: "Display" },
                            { glyph: "\uF0AD", name: "System" }
                        ]
                        Rectangle {
                            required property int index
                            required property var modelData
                            Layout.fillWidth: true
                            height: 40
                            radius: 10
                            color: win.tab === index ? Qt.rgba(1, 1, 1, 0.12) : tm.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                            border.width: win.tab === index ? 1 : 0
                            border.color: Qt.rgba(1, 1, 1, 0.12)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                spacing: 12
                                Text {
                                    text: modelData.glyph
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    color: win.tab === index ? Theme.colors.accent : Theme.colors.muted
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: win.tab === index ? Font.DemiBold : Font.Normal
                                    color: win.tab === index ? Theme.colors.fg : Theme.colors.muted
                                }
                            }
                            MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.tab = index }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 36; radius: 10
                        color: rm.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05)
                        Text { anchors.centerIn: parent; text: "Reset Defaults"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.fg }
                        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetAll() }
                    }
                }
            }

            // ── Right Content Pane ──
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 24
                spacing: 14

                // Header
                Text {
                    text: ["Bar", "Themes", "Appearance", "Display", "System"][win.tab]
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    color: Theme.colors.fg
                    opacity: win.previewing ? 0.18 : 1.0
                }

                // Scrollable Body
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: bodyCol.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: bodyCol
                        width: parent.width
                        spacing: 10

                        // ── BAR TAB ──
                        ColumnLayout {
                            visible: win.tab === 0
                            Layout.fillWidth: true
                            spacing: 10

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
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Bar Blur"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.colors.fg }
                                    Text { text: "Blur behind the solid-color bar"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.colors.muted }
                                }
                                PillToggle {
                                    checked: Config.barBlur
                                    onToggled: {
                                        const next = !Config.barBlur
                                        Config.preview("barBlur", next)
                                        Quickshell.execDetached(["hyprctl", "eval", "hl.layer_rule({ match = { namespace = \"quickshell-lite\" }, blur = " + next + ", ignore_alpha = 0.1 })"])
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
                            SliderCard {
                                sliderId: "radius"
                                label: "Bar Radius"
                                desc: "Rounded corners at rest"
                                value: Config.barRadius
                                minVal: 0; maxVal: 16
                                readout: Config.barRadius + " px"
                                onMoved: v => Config.preview("barRadius", Math.round(v))
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "24-hour clock"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                PillToggle { checked: Config.clock24h; onToggled: Config.preview("clock24h", !Config.clock24h) }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Show CPU cat"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                PillToggle { checked: Config.showCat; onToggled: Config.preview("showCat", !Config.showCat) }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Show media scroller"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                PillToggle { checked: Config.showMedia; onToggled: Config.preview("showMedia", !Config.showMedia) }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Show battery"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                PillToggle { checked: Config.showBattery; onToggled: Config.preview("showBattery", !Config.showBattery) }
                            }
                        }

                        // ── THEMES TAB (thumbnail grid matching screenshots) ──
                        ColumnLayout {
                            visible: win.tab === 1
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                visible: win.wallStatus !== ""
                                text: win.wallStatus
                                font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.accent
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 3
                                rowSpacing: 12
                                columnSpacing: 12

                                Repeater {
                                    model: win.wallpapers
                                    Rectangle {
                                        required property var modelData
                                        readonly property bool selected: win.currentWall === modelData.path
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 118
                                        radius: 14
                                        clip: true
                                        color: Qt.rgba(0, 0, 0, 0.35)
                                        border.width: selected ? 2 : 1
                                        border.color: selected ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.12)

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
                                            font.family: Theme.fontFamily; font.pixelSize: 28; color: Theme.colors.accent
                                        }

                                        Rectangle {
                                            visible: modelData.video
                                            anchors.top: parent.top; anchors.right: parent.right
                                            anchors.margins: 6
                                            width: 44; height: 18; radius: 5
                                            color: Qt.rgba(0, 0, 0, 0.65)
                                            Text { anchors.centerIn: parent; text: "VIDEO"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.colors.accent }
                                        }

                                        Rectangle {
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                            height: 30
                                            color: Qt.rgba(0, 0, 0, 0.55)
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                                text: modelData.name
                                                font.family: Theme.fontFamily; font.pixelSize: 11; color: "#ffffff"
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.applyWallpaper(modelData.path)
                                        }
                                    }
                                }

                                // "+ Your own" card matching screenshot
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 118
                                    radius: 14
                                    color: addCardMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.24)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.18)

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "+"; font.family: Theme.fontFamily; font.pixelSize: 26; color: Theme.colors.accent }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Your own"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.fg }
                                    }

                                    MouseArea {
                                        id: addCardMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wallFileDialog.open()
                                    }
                                }
                            }

                            // Inline custom wallpaper path box
                            Rectangle {
                                visible: win.showAddBox
                                Layout.fillWidth: true
                                implicitHeight: 46
                                radius: 10
                                color: Qt.rgba(0, 0, 0, 0.35)
                                border.width: 1; border.color: Theme.colors.accent

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 8
                                    spacing: 8

                                    TextInput {
                                        id: customPathInput
                                        Layout.fillWidth: true
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.fg
                                        text: win.addPathText
                                        onTextEdited: win.addPathText = text
                                        onAccepted: win.addCustomWallpaper(text)

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: !parent.text
                                            text: "Paste image or video path (e.g. ~/Downloads/wall.mp4)"
                                            font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.muted
                                        }
                                    }

                                    Rectangle {
                                        width: 82; height: 30; radius: 7
                                        color: Theme.colors.accent
                                        Text { anchors.centerIn: parent; text: "Add"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.colors.accentText }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.addCustomWallpaper(customPathInput.text) }
                                    }
                                }
                            }
                        }

                        // ── APPEARANCE TAB (Blur controls) ──
                        ColumnLayout {
                            visible: win.tab === 2
                            Layout.fillWidth: true
                            spacing: 10

                            CardRow {
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Blur behind windows"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.colors.fg }
                                    Text { text: "Hyprland frosted glass blur"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.colors.muted }
                                }
                                PillToggle {
                                    checked: Config.blurEnabled
                                    onToggled: {
                                        const next = !Config.blurEnabled
                                        Config.preview("blurEnabled", next)
                                        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { enabled = " + next + " } } })"])
                                    }
                                }
                            }
                            SliderCard {
                                sliderId: "blurSize"
                                label: "Blur Size"
                                desc: "Radius (default 8)"
                                value: Config.blurSize
                                minVal: 1; maxVal: 20
                                readout: String(Config.blurSize)
                                onMoved: v => {
                                    const n = Math.round(v)
                                    Config.preview("blurSize", n)
                                    Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { size = " + n + " } } })"])
                                }
                            }
                            SliderCard {
                                sliderId: "blurPasses"
                                label: "Blur Passes"
                                desc: "Smoothness (default 4)"
                                value: Config.blurPasses
                                minVal: 1; maxVal: 6
                                readout: String(Config.blurPasses)
                                onMoved: v => {
                                    const n = Math.round(v)
                                    Config.preview("blurPasses", n)
                                    Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { passes = " + n + " } } })"])
                                }
                            }
                            SliderCard {
                                sliderId: "blurVibrancy"
                                label: "Vibrancy"
                                desc: "Color boost through glass"
                                value: Config.blurVibrancy
                                minVal: 0; maxVal: 1
                                readout: Math.round(Config.blurVibrancy * 100) + "%"
                                onMoved: v => {
                                    const n = Math.round(v * 100) / 100
                                    Config.preview("blurVibrancy", n)
                                    Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { vibrancy = " + n + " } } })"])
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
                        }

                        // ── DISPLAY TAB ──
                        ColumnLayout {
                            visible: win.tab === 3
                            Layout.fillWidth: true
                            spacing: 10

                            Repeater {
                                model: win.monitors
                                CardRow {
                                    required property var modelData
                                    Text { text: "\uF108"; font.family: Theme.fontFamily; font.pixelSize: 16; color: Theme.colors.accent }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 2
                                        Text { text: modelData.description || modelData.name; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.colors.fg; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: modelData.name + "  ·  " + modelData.width + "×" + modelData.height + " @ " + Math.round(modelData.refreshRate) + " Hz"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.muted }
                                    }
                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: [1.0, 1.25, 1.5]
                                            Rectangle {
                                                required property real modelData
                                                width: 48; height: 28; radius: 7
                                                color: Qt.rgba(1, 1, 1, 0.1)
                                                Text { anchors.centerIn: parent; text: Math.round(modelData * 100) + "%"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.fg }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: Quickshell.execDetached(["hyprctl", "eval", "hl.monitor({ output = \"" + parent.parent.parent.modelData.name + "\", scale = " + modelData + " })"])
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── SYSTEM TAB ──
                        ColumnLayout {
                            visible: win.tab === 4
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
                                Text { Layout.fillWidth: true; text: "Wi-Fi"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                Text { text: win.wifi.connected ? win.wifi.ssid + " (" + win.wifi.signal + "%)" : "Disconnected"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.muted }
                            }
                            CardRow {
                                Text { Layout.fillWidth: true; text: "Mullvad VPN"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                Text {
                                    text: win.wifi.vpnConnected ? ("Connected" + (win.wifi.vpnRelay ? " · " + win.wifi.vpnRelay : "")) : "Disconnected"
                                    font.family: Theme.fontFamily; font.pixelSize: 12
                                    color: win.wifi.vpnConnected ? Theme.colors.good : Theme.colors.muted
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 12
                                    color: Qt.rgba(0, 0, 0, 0.24); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                                    Text { anchors.centerIn: parent; text: "Switch to Noctalia v5"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.cancelAndClose(); Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/switch-shell", "noctalia"]) } }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 12
                                    color: Qt.rgba(0, 0, 0, 0.24); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                                    Text { anchors.centerIn: parent; text: "Switch to gentoolarp-shell"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.cancelAndClose(); Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/switch-shell", "gentoolarp"]) } }
                                }
                            }
                        }
                    }
                }

                // Footer: Cancel / Save
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    opacity: win.previewing ? 0.15 : 1.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Text {
                        Layout.fillWidth: true
                        text: Config.hasTrial ? "Unsaved changes — click Save to keep" : ""
                        font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.warn
                    }

                    Rectangle {
                        width: 96; height: 36; radius: 10
                        color: cm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                        Text { anchors.centerIn: parent; text: Config.hasTrial ? "Cancel" : "Close"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.colors.fg }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cancelAndClose() }
                    }

                    Rectangle {
                        width: 96; height: 36; radius: 10
                        color: Config.hasTrial ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.08)
                        opacity: Config.hasTrial ? 1.0 : 0.45
                        Text { anchors.centerIn: parent; text: "Save"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; color: Config.hasTrial ? Theme.colors.accentText : Theme.colors.muted }
                        MouseArea { anchors.fill: parent; enabled: Config.hasTrial; cursorShape: Qt.PointingHandCursor; onClicked: win.saveAndClose() }
                    }
                }
            }
        }
    }
}
