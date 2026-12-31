//@ pragma Env QT_FFMPEG_DECODING_HW_DEVICE_TYPES=,
//@ pragma Env QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=,
//@ pragma Env QSG_ATLAS_WIDTH=1024
//@ pragma Env QSG_ATLAS_HEIGHT=512

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// Noctalia v5 replica bar with auto resolution scaling, gentoolarp-shell spring morph panels,
// CPU cat, media scroller, Wi-Fi + Mullvad shield, volume slider, tabbed settings,
// video wallpaper & live OKLCH + Hyprland color theming.
PanelWindow {
    id: bar

    // ── Auto UI & bar scaling extrapolated from logical screen height ──
    // baseScale depends ONLY on screen resolution so Settings panels & sliders NEVER
    // resize under your cursor while dragging the Bar Scale slider.
    readonly property real screenH: screen ? (screen.height / Math.max(1, screen.devicePixelRatio)) : 1200
    readonly property real baseUiScale: Math.max(0.9, Math.min(1.8, Math.round((screenH / 1050) * 100) / 100))
    readonly property real baseBarScale: baseUiScale / 0.8
    readonly property real panelScale: Math.max(1.0, baseBarScale * 0.82)

    readonly property real uiScale: baseUiScale * Config.scaleOffset * (Config.dpi / 96.0)
    readonly property real barScale: uiScale / 0.8

    readonly property int barHeight: Math.round(21 * barScale)
    readonly property int barPad: Math.round(12 * barScale)
    readonly property int widgetGap: Math.round(Config.widgetSpacing * barScale)
    readonly property int iconGap: Math.round(Config.iconGap * barScale)
    readonly property int fontPx: Math.round(11 * barScale)
    readonly property int iconPx: Math.round(12 * barScale)
    readonly property int logoPx: Math.round(15 * barScale)
    readonly property int catPx: Math.round(17 * barScale)

    property date currentTime: new Date()
    property string activePanel: ""        // "", "menu", "wifi", "calendar", "media", "wallpapers", "volume", "settings"
    property string lastPanel: "menu"
    readonly property bool panelOpen: activePanel !== ""

    // Audio (PipeWire)
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool sinkReady: sink !== null && sink.audio !== null
    readonly property int volume: sinkReady ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: sinkReady ? sink.audio.muted : false
    PwObjectTracker { objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : [] }

    function openSettings(tabIdx) {
        activePanel = ""
        settingsLoader.active = true
        Qt.callLater(() => {
            if (!settingsLoader.item) return
            if (settingsLoader.item.opened && tabIdx === undefined) settingsLoader.item.cancelAndClose()
            else settingsLoader.item.open(tabIdx !== undefined ? tabIdx : 0)
        })
    }

    function openSetup() {
        activePanel = ""
        setupLoader.active = true
        Qt.callLater(() => {
            if (!setupLoader.item) return
            if (setupLoader.item.opened) setupLoader.item.cancel()
            else setupLoader.item.open()
        })
    }

    function openSysInfo() {
        activePanel = ""
        sysInfoLoader.active = true
        Qt.callLater(() => {
            if (!sysInfoLoader.item) return
            if (sysInfoLoader.item.opened) sysInfoLoader.item.close()
            else sysInfoLoader.item.open()
        })
    }

    function lockScreen() {
        activePanel = ""
        sysMenu.close()
        Quickshell.execDetached([
            "sh", "-c",
            "setsid -f qs -p \"$HOME/.config/quickshell-lite/lock.qml\" </dev/null >/tmp/quickshell-lite-lock.log 2>&1"
        ])
    }

    function triggerPowerVortex(action, overrideStyle) {
        activePanel = ""
        sysMenu.close()
        vortexLoader.active = true
        Qt.callLater(() => {
            if (vortexLoader.item) vortexLoader.item.trigger(action, overrideStyle)
        })
    }

    function openCustomizer() {
        activePanel = ""
        sysMenu.close()
        customizerLoader.active = true
        Qt.callLater(() => {
            if (!customizerLoader.item) return
            if (customizerLoader.item.opened) customizerLoader.item.cancelAndClose()
            else customizerLoader.item.open()
        })
    }

    function takeScreenshot() {
        Quickshell.execDetached([
            "sh", "-c",
            "mkdir -p \"$HOME/Pictures/Screenshots\"; " +
            "if command -v hyprshot >/dev/null 2>&1; then hyprshot -m region -o \"$HOME/Pictures/Screenshots\"; " +
            "elif command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then grim -g \"$(slurp)\" \"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\"; fi"
        ])
    }

    function runAction(actionId, anchorX, andList) {
        if (!actionId || actionId === "none") return
        const extras = Array.isArray(andList) ? andList : []
        const telemetry = ["cpu", "ram", "temp", "disk", "netspeed"]

        // Compatible AND combos!
        if (actionId === "sysmon") {
            sysMonPanel.modules = ["cpu", "ram", "temp", "disk", "netspeed"]
            togglePanel("sysmon")
            return
        }
        if (telemetry.indexOf(actionId) >= 0) {
            const mods = [actionId].concat(extras.filter(x => telemetry.indexOf(x) >= 0 && x !== actionId))
            if (mods.length === 1 && mods[0] === "cpu") {
                togglePanel("cpu")
            } else {
                sysMonPanel.modules = mods
                togglePanel("sysmon")
            }
            return
        }
        if ((actionId === "brightness" && extras.indexOf("nightlight") >= 0)
            || (actionId === "nightlight" && extras.indexOf("brightness") >= 0)) {
            brightnessPanel.forceNightLight = true
            togglePanel("brightness")
            return
        }
        if ((actionId === "volume" && extras.indexOf("media") >= 0)
            || (actionId === "media" && extras.indexOf("volume") >= 0)) {
            togglePanel("media-big")
            return
        }

        if (actionId === "mute") { toggleMute(); return }
        if (actionId === "playpause") { mediaState.toggle(); return }
        if (actionId === "screenshot") { takeScreenshot(); return }
        if (actionId === "nightlight") {
            if (!Deps.hasNightLight) return
            const next = !Config.nightLight
            Config.set("nightLight", next)
            Compositor.applyNightLight(next, Config.nightLightTemp)
            return
        }
        if (actionId === "menu") {
            activePanel = ""
            sysMenu.toggle(anchorX !== undefined ? anchorX : (bar.barPad + 12))
            return
        }
        if (actionId === "brightness") brightnessPanel.forceNightLight = false
        togglePanel(actionId)
    }

    function handleWidgetClick(widgetId, mouseButton, defaultLeft, defaultRight, defaultMiddle, anchorX) {
        const key = mouseButton === Qt.RightButton ? "rightClick"
                  : mouseButton === Qt.MiddleButton ? "middleClick"
                  : "leftClick"
        const def = mouseButton === Qt.RightButton ? (defaultRight || "none")
                  : mouseButton === Qt.MiddleButton ? (defaultMiddle || "none")
                  : (defaultLeft || "none")
        const chosen = Config.widgetOpt(widgetId, key, "default")
        const ands = chosen === "default" ? [] : (Config.widgetOpt(widgetId, key + "And", []) || [])
        runAction(chosen === "default" ? def : chosen, anchorX, ands)
    }

    function formatClock(dt) {
        const showDate = Config.widgetOpt("clock", "showDate", true)
        const customTime = Config.timeFormat.trim()
        const customDate = Config.dateFormat.trim()
        let timeStr = ""
        if (customTime !== "") {
            timeStr = Qt.formatDateTime(dt, customTime)
        } else if (Config.clock24h) {
            timeStr = Qt.formatDateTime(dt, "HH:mm")
        } else {
            timeStr = (dt.getHours() % 12 || 12) + ":" + Qt.formatDateTime(dt, "mm AP")
        }
        if (!showDate) return timeStr
        const dateStr = customDate !== "" ? Qt.formatDateTime(dt, customDate) : Qt.formatDateTime(dt, "dddd, MMMM d")
        return dateStr !== "" ? (timeStr + " | " + dateStr) : timeStr
    }

    function togglePanel(name) {
        if (name === "settings") { openSettings(0); return }
        if (name === "wallpapers") { openSettings(1); return }
        if (name === "setup") { openSetup(); return }
        if (name === "sysinfo") { openSysInfo(); return }
        if (name === "customize") { openCustomizer(); return }
        if (name === "lock") { lockScreen(); return }
        if (name === "vortex-test") { triggerPowerVortex("preview"); return }
        if (name === "menu") {
            activePanel = ""
            sysMenu.toggle(bar.barPad + 12)
            return
        }
        sysMenu.close()
        if (activePanel === name) { activePanel = ""; return }
        const fresh = !panelOpen || morph < 0.01
        lastPanel = name
        activePanel = name
        if (fresh) {
            wifiMix.snap(); calMix.snap(); mediaMix.snap(); mediaBigMix.snap(); volMix.snap(); brightMix.snap(); cpuMix.snap(); sysMonMix.snap(); timerMix.snap()
            wSpring.snap(); hSpring.snap()
        }
        if (name === "wifi") wifiPanel.reset()
        else if (name === "calendar") calPanel.reset()
        else if (name === "media") mediaPanel.reset()
        else if (name === "media-big") mediaBigPanel.reset()
        else if (name === "volume") volumePanel.reset()
        else if (name === "brightness") brightnessPanel.reset()
        else if (name === "cpu") cpuPanel.reset()
        else if (name === "sysmon") sysMonPanel.reset()
        else if (name === "timer") timerPanel.reset()
    }

    function setVolume(val) {
        if (!sinkReady) return
        sink.audio.volume = Math.max(0, Math.min(1.5, val))
        if (val > 0 && sink.audio.muted) sink.audio.muted = false
    }

    function nudgeVolume(steps) {
        if (!sinkReady) return
        setVolume(sink.audio.volume + steps * 0.05)
    }

    function toggleMute() {
        if (sinkReady) sink.audio.muted = !sink.audio.muted
    }

    function setWallpaper(path) {
        Quickshell.execDetached([
            Quickshell.env("HOME") + "/.config/quickshell-lite/scripts/wallpaper-set.sh",
            path
        ])
    }

    function applySavedCompositorSettings() {
        Compositor.applyBlur(Config.blurEnabled, Config.blurSize, Config.blurPasses, Config.blurVibrancy, Config.barBlur)
        Compositor.applyColors(Theme.colors)
        if (Config.cursorTheme) Compositor.setCursor(Config.cursorTheme, Config.cursorSize)
        if (Config.dpi !== 96) Compositor.setDpi(Config.dpi)
        if (Config.nightLight) Compositor.applyNightLight(true, Config.nightLightTemp)
        const scales = Config.monitorScales || ({})
        for (const out in scales) {
            const s = Number(scales[out])
            if (s >= 0.5 && s <= 3.0) Compositor.setMonitorScale(out, s)
        }
    }

    Component.onCompleted: Qt.callLater(applySavedCompositorSettings)

    // State services
    SystemStats { id: stats }
    BrightnessState { id: brightnessState }
    MediaState { id: mediaState }
    WifiState { id: wifiState }
    TimerState {
        id: timerState
        onCompleted: (title, detail) => {
            bar.showCalToast(title, detail)
            if (Deps.hasNotifySend) {
                Quickshell.execDetached(["notify-send", "-a", "john-shell", title, detail])
            }
        }
    }
    CalendarStore {
        id: calendarStore
        onEventDue: (key, label) => {
            const niceDate = Qt.formatDate(calendarStore.dateFor(key), "ddd, MMM d")
            const body = (label && label.trim() !== "") ? label.trim() : ("Marked date: " + niceDate)
            bar.showCalToast("Calendar · " + niceDate, body)
            if (Deps.hasNotifySend) {
                Quickshell.execDetached(["notify-send", "-a", "john-shell", "Calendar · " + niceDate, body])
            }
        }
    }

    // Built-in frosted-glass notification toast (works even without mako/dunst/swaync!)
    property string calToastTitle: ""
    property string calToastBody: ""
    property bool calToastOpen: false

    function showCalToast(title, body) {
        calToastTitle = title
        calToastBody = body
        calToastOpen = true
        calToastTimer.restart()
    }

    Timer {
        id: calToastTimer
        interval: 8000
        onTriggered: if (!calToastWin.hovered) bar.calToastOpen = false
    }

    PanelWindow {
        id: calToastWin
        property bool hovered: toastMouse.containsMouse
        anchors { top: true; right: true }
        margins { top: Config.barMarginTop + bar.barHeight + 12; right: 14 }
        implicitWidth: 330
        implicitHeight: toastCard.implicitHeight + 16
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-lite"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"
        visible: toastSpring.value > 0.01

        Spring { id: toastSpring; target: bar.calToastOpen ? 1 : 0; omega: 20; zeta: 0.82 }

        Rectangle {
            id: toastCard
            anchors.horizontalCenter: parent.horizontalCenter
            y: (1 - toastSpring.value) * -28
            width: parent.width - 8
            implicitHeight: toastRow.implicitHeight + 26
            radius: 16
            opacity: Math.max(0, Math.min(1, toastSpring.value))
            scale: 0.92 + 0.08 * toastSpring.value
            color: Qt.rgba(Qt.color(Theme.colors.bg ?? "#141418").r, Qt.color(Theme.colors.bg ?? "#141418").g, Qt.color(Theme.colors.bg ?? "#141418").b, 0.72)
            border.width: 1
            border.color: Qt.rgba(Qt.color(Theme.colors.accent ?? "#89b4fa").r, Qt.color(Theme.colors.accent ?? "#89b4fa").g, Qt.color(Theme.colors.accent ?? "#89b4fa").b, 0.55)

            RowLayout {
                id: toastRow
                anchors.fill: parent
                anchors.margins: 13
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    Layout.alignment: Qt.AlignTop
                    radius: 10
                    color: Qt.rgba(Qt.color(Theme.colors.accent ?? "#89b4fa").r, Qt.color(Theme.colors.accent ?? "#89b4fa").g, Qt.color(Theme.colors.accent ?? "#89b4fa").b, 0.22)
                    Text {
                        anchors.centerIn: parent
                        text: "\uF073"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        color: Theme.colors.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: bar.calToastTitle
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.colors.accent
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: bar.calToastBody
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.colors.fg
                        wrapMode: Text.WordWrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignTop
                    text: "\uF00D"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.colors.muted
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.calToastOpen = false
                    }
                }
            }

            MouseArea {
                id: toastMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onExited: if (bar.calToastOpen) calToastTimer.restart()
                onClicked: mouse => {
                    bar.calToastOpen = false
                    if (mouse.button === Qt.LeftButton) bar.togglePanel("calendar")
                }
            }
        }
    }

    // Lazy-loaded heavy overlay windows (zero idle RAM until opened, unloaded when closed!)
    LazyLoader {
        id: settingsLoader
        SettingsWindow {
            wifi: wifiState
            volume: bar.volume
            muted: bar.muted
            onWallpaperPicked: path => bar.setWallpaper(path)
            onOpenSetupWizard: bar.openSetup()
            onOpenBarCustomizer: bar.openCustomizer()
            onPreviewPowerAnimation: style => bar.triggerPowerVortex("preview", style)
            onVolumeChangedByUser: val => bar.setVolume(val)
            onMuteToggled: bar.toggleMute()
            onDismissed: Qt.callLater(() => settingsLoader.active = false)
        }
    }

    LazyLoader {
        id: setupLoader
        SetupWizard {
            wifi: wifiState
            hasBattery: stats.hasBattery
            onWallpaperPicked: path => bar.setWallpaper(path)
            onFinished: Qt.callLater(() => setupLoader.active = false)
        }
    }

    LazyLoader {
        id: sysInfoLoader
        SystemInfoWindow {
            onOpenedChanged: if (!opened) Qt.callLater(() => sysInfoLoader.active = false)
        }
    }

    LazyLoader {
        id: vortexLoader
        PowerVortex {
            onFinished: Qt.callLater(() => vortexLoader.active = false)
        }
    }

    LazyLoader {
        id: customizerLoader
        BarCustomizer {
            barBottomY: Config.barMarginTop + bar.barHeight + 4
            onDismissed: Qt.callLater(() => customizerLoader.active = false)
        }
    }

    // Transparent desktop background click-catcher (right-click wallpaper -> Themes)
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "quickshell-lite-bg-click"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: bar.openSettings(1)
        }
    }

    Timer {
        interval: 1000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            bar.currentTime = new Date()
            if (bar.currentTime.getSeconds() === 0) calendarStore.checkDue(bar.currentTime)
        }
    }

    // Morph physics (from gentoolarp-shell)
    Spring { id: morphSpring; target: bar.panelOpen ? 1 : 0; omega: 18; zeta: 0.78 }
    readonly property real morph: Math.max(0, morphSpring.value)
    readonly property real maxPanelHeight: Math.max(
        wifiPanel.implicitHeight,
        calPanel.implicitHeight,
        mediaPanel.implicitHeight,
        mediaBigPanel.implicitHeight,
        volumePanel.implicitHeight,
        brightnessPanel.implicitHeight,
        cpuPanel.implicitHeight,
        sysMonPanel.implicitHeight,
        timerPanel.implicitHeight,
        sysMenu.maxHeight
    ) + 24

    Spring {
        id: wSpring; omega: 20; zeta: 0.88
        target: bar.lastPanel === "wifi" ? wifiPanel.implicitWidth
              : bar.lastPanel === "calendar" ? calPanel.implicitWidth
              : bar.lastPanel === "media" ? mediaPanel.implicitWidth
              : bar.lastPanel === "media-big" ? mediaBigPanel.implicitWidth
              : bar.lastPanel === "volume" ? volumePanel.implicitWidth
              : bar.lastPanel === "brightness" ? brightnessPanel.implicitWidth
              : bar.lastPanel === "cpu" ? cpuPanel.implicitWidth
              : bar.lastPanel === "sysmon" ? sysMonPanel.implicitWidth
              : bar.lastPanel === "timer" ? timerPanel.implicitWidth
              : calPanel.implicitWidth
    }
    Spring {
        id: hSpring; omega: 20; zeta: 0.88
        target: bar.lastPanel === "wifi" ? wifiPanel.implicitHeight
              : bar.lastPanel === "calendar" ? calPanel.implicitHeight
              : bar.lastPanel === "media" ? mediaPanel.implicitHeight
              : bar.lastPanel === "media-big" ? mediaBigPanel.implicitHeight
              : bar.lastPanel === "volume" ? volumePanel.implicitHeight
              : bar.lastPanel === "brightness" ? brightnessPanel.implicitHeight
              : bar.lastPanel === "cpu" ? cpuPanel.implicitHeight
              : bar.lastPanel === "sysmon" ? sysMonPanel.implicitHeight
              : bar.lastPanel === "timer" ? timerPanel.implicitHeight
              : calPanel.implicitHeight
    }

    anchors { top: true; left: true; right: true }
    implicitHeight: Math.max(barHeight + Config.barMarginTop + Config.barMarginBottom, maxPanelHeight + Config.barMarginTop)
    exclusiveZone: barHeight + Config.barMarginTop + Config.barMarginBottom
    color: "transparent"
    WlrLayershell.namespace: "quickshell-lite"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: (bar.panelOpen || sysMenu.opened) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: Region { item: (bar.panelOpen || sysMenu.opened) ? fullHit : barHit }
    Item { id: barHit; x: Config.barMarginX; y: Config.barMarginTop; width: bar.width - Config.barMarginX * 2; height: bar.barHeight }
    Item { id: fullHit; anchors.fill: parent }

    MouseArea {
        anchors.fill: parent
        enabled: bar.panelOpen || sysMenu.opened
        onPressed: {
            bar.activePanel = ""
            sysMenu.close()
        }
    }

    IpcHandler {
        target: "shell"
        function toggle(name: string): void { bar.togglePanel(name) }
        function close(): void { bar.activePanel = "" }
        function scale(): string { return bar.screenH + "px -> uiScale=" + bar.uiScale.toFixed(2) + " barHeight=" + bar.barHeight + " panelScale=" + bar.panelScale.toFixed(2) }
    }

    // Morphing shape — flush or floating Noctalia bar at morph=0, gentoolarp-shell rounded glass island at morph=1
    Item {
        id: shape
        readonly property real contentShown: Math.max(0, Math.min(1, (bar.morph - 0.32) / 0.55))
        readonly property real targetRadius: bar.lastPanel === "media" ? 32 : 24
        readonly property real radius: Config.barRadius + (targetRadius - Config.barRadius) * Math.min(1, bar.morph)
        readonly property real restWidth: Math.max(200, bar.width - Config.barMarginX * 2)

        width: restWidth + (wSpring.value - restWidth) * bar.morph
        height: bar.barHeight + (hSpring.value - bar.barHeight) * bar.morph
        x: (bar.width - width) / 2
        y: Config.barMarginTop + (Math.max(8, Config.barMarginTop) - Config.barMarginTop) * Math.min(1, bar.morph)
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: shape.radius
            color: Theme.colors.barGlass ?? Theme.colors.bg
            opacity: Math.min(0.52, Config.barOpacity + 0.08 * Math.min(1, bar.morph))
            Behavior on color { ColorAnimation { duration: 320; easing.type: Easing.OutCubic } }
        }

        MouseArea { anchors.fill: parent; enabled: bar.panelOpen }

        // Right-clicking any open panel (except Media / Expanded Media) closes it immediately
        MouseArea {
            anchors.fill: parent
            z: 50
            enabled: bar.panelOpen && bar.activePanel !== "media" && bar.activePanel !== "media-big"
            acceptedButtons: Qt.RightButton
            onClicked: bar.activePanel = ""
        }

        Spring { id: wifiMix; target: bar.lastPanel === "wifi" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: calMix; target: bar.lastPanel === "calendar" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: mediaMix; target: bar.lastPanel === "media" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: mediaBigMix; target: bar.lastPanel === "media-big" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: volMix; target: bar.lastPanel === "volume" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: brightMix; target: bar.lastPanel === "brightness" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: cpuMix; target: bar.lastPanel === "cpu" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: sysMonMix; target: bar.lastPanel === "sysmon" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: timerMix; target: bar.lastPanel === "timer" ? 1 : 0; omega: 22; zeta: 1 }

        WifiPanel {
            id: wifiPanel
            anchors.horizontalCenter: parent.horizontalCenter
            wifi: wifiState
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * wifiMix.value
            visible: bar.morph > 0.01 && wifiMix.value > 0.01
            enabled: bar.activePanel === "wifi"
            onDismissed: bar.activePanel = ""
        }

        CalendarPanel {
            id: calPanel
            anchors.horizontalCenter: parent.horizontalCenter
            now: bar.currentTime
            fontFamily: Theme.fontFamily
            reveal: bar.morph
            store: calendarStore
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * calMix.value
            visible: bar.morph > 0.01 && calMix.value > 0.01
            enabled: bar.activePanel === "calendar"
            onDismissed: bar.activePanel = ""
        }

        MediaPanel {
            id: mediaPanel
            anchors.horizontalCenter: parent.horizontalCenter
            media: mediaState
            fontFamily: Theme.fontFamily
            volume: bar.volume
            muted: bar.muted
            reveal: bar.morph
            radius: shape.radius
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * mediaMix.value
            visible: bar.morph > 0.01 && mediaMix.value > 0.01
            enabled: bar.activePanel === "media"
            onScrolled: steps => bar.nudgeVolume(steps)
            onExpandRequested: bar.togglePanel("media-big")
            onDismissed: bar.activePanel = ""
        }

        ExpandedMediaPanel {
            id: mediaBigPanel
            anchors.horizontalCenter: parent.horizontalCenter
            media: mediaState
            volume: bar.volume
            muted: bar.muted
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * mediaBigMix.value
            visible: bar.morph > 0.01 && mediaBigMix.value > 0.01
            enabled: bar.activePanel === "media-big"
            onCollapseRequested: bar.togglePanel("media")
            onVolumeChangedByUser: val => bar.setVolume(val)
            onMuteToggled: bar.toggleMute()
            onDismissed: bar.activePanel = ""
        }

        VolumePanel {
            id: volumePanel
            anchors.horizontalCenter: parent.horizontalCenter
            volume: bar.volume
            muted: bar.muted
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * volMix.value
            visible: bar.morph > 0.01 && volMix.value > 0.01
            enabled: bar.activePanel === "volume"
            onVolumeChangedByUser: val => bar.setVolume(val)
            onMuteToggled: bar.toggleMute()
            onDismissed: bar.activePanel = ""
        }

        BrightnessPanel {
            id: brightnessPanel
            property bool forceNightLight: false
            anchors.horizontalCenter: parent.horizontalCenter
            level: brightnessState.level
            available: brightnessState.available
            showNightLight: forceNightLight || Config.widgetOpt("brightness", "showNightLight", true)
            nightLightOn: Config.nightLight
            nightLightTemp: Config.nightLightTemp
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * brightMix.value
            visible: bar.morph > 0.01 && brightMix.value > 0.01
            enabled: bar.activePanel === "brightness"
            onLevelChangedByUser: pct => brightnessState.set(pct)
            onNightLightToggled: {
                const next = !Config.nightLight
                Config.set("nightLight", next)
                Compositor.applyNightLight(next, Config.nightLightTemp)
            }
            onNightLightTempEdited: k => {
                Config.set("nightLightTemp", k)
                if (!Config.nightLight) Config.set("nightLight", true)
                Compositor.applyNightLight(true, k)
            }
            onDismissed: bar.activePanel = ""
        }

        CpuPanel {
            id: cpuPanel
            anchors.horizontalCenter: parent.horizontalCenter
            cpu: stats.cpu
            memUsedGb: stats.memUsedGb
            memPct: stats.memPct
            showRam: Config.widgetOpt("cat", "showRam", false)
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * cpuMix.value
            visible: bar.morph > 0.01 && cpuMix.value > 0.01
            enabled: bar.activePanel === "cpu"
            onDismissed: bar.activePanel = ""
        }

        SysMonPanel {
            id: sysMonPanel
            anchors.horizontalCenter: parent.horizontalCenter
            stats: stats
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * sysMonMix.value
            visible: bar.morph > 0.01 && sysMonMix.value > 0.01
            enabled: bar.activePanel === "sysmon"
            onDismissed: bar.activePanel = ""
        }

        TimerPanel {
            id: timerPanel
            anchors.horizontalCenter: parent.horizontalCenter
            state: timerState
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * timerMix.value
            visible: bar.morph > 0.01 && timerMix.value > 0.01
            enabled: bar.activePanel === "timer"
            onDismissed: bar.activePanel = ""
        }

        // ── Exact Noctalia v5 Bar Content ──
        Item {
            id: barContent
            readonly property real shown: Math.max(0, 1 - bar.morph / 0.36)
            width: shape.restWidth
            height: bar.barHeight
            anchors.horizontalCenter: parent.horizontalCenter
            scale: 0.97 + 0.03 * shown
            opacity: shown
            visible: shown > 0.01

            // Right-clicking empty bar space (not any widget button) opens the control panel menu
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: mouse => {
                    bar.activePanel = ""
                    sysMenu.toggle(barContent.mapToItem(null, mouse.x, 0).x)
                }
            }

            // Dynamic bar widget registry (15 widgets, rearrangeable via BarCustomizer!)
            function widgetComponent(id) {
                switch (id) {
                case "logo": return wLogo
                case "workspaces": return wWorkspaces
                case "cat": return wCat
                case "clock": return wClock
                case "media": return wMedia
                case "network": return wNetwork
                case "battery": return wBattery
                case "volume": return wVolume
                case "nightlight": return wNightlight
                case "brightness": return wBrightness
                case "timer": return wTimer
                case "sysmon": return wSysmon
                case "ram": return wRam
                case "temp": return wTemp
                case "disk": return wDisk
                case "netspeed": return wNetspeed
                case "lock": return wLock
                case "screenshot": return wScreenshot
                case "power": return wPower
                default: return null
                }
            }

            function widgetActive(id) {
                if (id === "cat") return Config.showCat
                if (id === "media") return Config.showMedia && mediaState.active && mediaState.title !== ""
                if (id === "battery") return Config.showBattery && stats.hasBattery
                if (id === "brightness") return brightnessState.available
                return true
            }

            // START (Left)
            Row {
                anchors.left: parent.left
                anchors.leftMargin: bar.barPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: bar.widgetGap
                Repeater {
                    model: Config.barLeft
                    Loader {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        active: barContent.widgetActive(modelData)
                        visible: active
                        sourceComponent: barContent.widgetComponent(modelData)
                    }
                }
            }

            // CENTER
            Row {
                anchors.centerIn: parent
                spacing: bar.widgetGap
                Repeater {
                    model: Config.barCenter
                    Loader {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        active: barContent.widgetActive(modelData)
                        visible: active
                        sourceComponent: barContent.widgetComponent(modelData)
                    }
                }

                // Auto live timer badge if a timer is running and "timer" widget isn't placed on bar
                Rectangle {
                    visible: timerState.anyRunning
                        && Config.barLeft.indexOf("timer") < 0
                        && Config.barCenter.indexOf("timer") < 0
                        && Config.barRight.indexOf("timer") < 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: tBadgeRow.implicitWidth + Math.round(12 * bar.barScale)
                    height: Math.round(18 * bar.barScale)
                    radius: height / 2
                    color: Qt.rgba(Qt.color(Theme.colors.accent ?? "#89b4fa").r, Qt.color(Theme.colors.accent ?? "#89b4fa").g, Qt.color(Theme.colors.accent ?? "#89b4fa").b, 0.28)
                    border.width: 1; border.color: Theme.colors.accent
                    scale: tBadgeMouse.pressed ? 0.9 : tBadgeMouse.containsMouse ? 1.1 : 1.0
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                    Row {
                        id: tBadgeRow
                        anchors.centerIn: parent
                        spacing: Math.round(4 * bar.barScale)
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "\uF017"; font.family: Theme.fontFamily; font.pixelSize: Math.round(10 * bar.barScale); color: Theme.colors.accent }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: timerState.barReadout; font.family: Theme.fontFamily; font.pixelSize: Math.round(10 * bar.barScale); font.weight: Font.DemiBold; color: Theme.colors.fg }
                    }
                    MouseArea { id: tBadgeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.togglePanel("timer") }
                }
            }

            // END (Right)
            Row {
                anchors.right: parent.right
                anchors.rightMargin: bar.barPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: bar.widgetGap
                Repeater {
                    model: Config.barRight
                    Loader {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        active: barContent.widgetActive(modelData)
                        visible: active
                        sourceComponent: barContent.widgetComponent(modelData)
                    }
                }
            }

            // ── Widget Component Definitions ──
            Component {
                id: wLogo
                Item {
                    readonly property real isc: Config.widgetScale("logo") * Config.widgetIconScale("logo")
                    width: Math.round(bar.logoPx * isc); height: width
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: Config.hoverEffect && (lm.containsMouse || sysMenu.opened) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (lm.pressed ? 0.85 : (lm.containsMouse || sysMenu.opened) ? 1.15 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Text {
                        anchors.centerIn: parent; text: Distro.glyph
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.logoPx * parent.isc); color: Theme.colors.fg
                        scale: Config.hoverEffect ? (lm.pressed ? 0.82 : (lm.containsMouse || sysMenu.opened) ? 1.2 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.8 } }
                    }
                    MouseArea {
                        id: lm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("logo", m.button, "menu", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wWorkspaces
                Workspaces {
                    count: Config.workspaces
                    uiScale: bar.barScale * Config.widgetScale("workspaces")
                    iconScale: Config.widgetIconScale("workspaces")
                    onClickedButton: (btn, ax) => bar.handleWidgetClick("workspaces", btn, "none", "none", "none", ax)
                }
            }

            Component {
                id: wCat
                Item {
                    readonly property real ws: Config.widgetScale("cat")
                    readonly property real isc: ws * Config.widgetIconScale("cat")
                    visible: Config.showCat
                    implicitWidth: catRow.implicitWidth; implicitHeight: catRow.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && cm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (cm.pressed ? 0.88 : cm.containsMouse ? 1.18 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Row {
                        id: catRow; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (cm.pressed ? 0.88 : cm.containsMouse ? 1.18 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                        CpuCat {
                            id: barCat; anchors.verticalCenter: parent.verticalCenter
                            cpu: stats.cpu; catSize: Math.round(bar.catPx * parent.parent.isc)
                            tint: stats.cpu > 80 ? Theme.colors.crit : stats.cpu > 50 ? Theme.colors.warn : Theme.colors.fg
                        }
                        Text {
                            visible: Config.widgetOpt("cat", "showCpuText", false)
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(stats.cpu) + "%"
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg
                        }
                    }
                    MouseArea {
                        id: cm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("cat", m.button, "cpu", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wClock
                Item {
                    readonly property real ws: Config.widgetScale("clock")
                    width: ct.implicitWidth; height: ct.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && clkm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (clkm.pressed ? 0.94 : clkm.containsMouse ? 1.08 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Text {
                        id: ct
                        text: bar.formatClock(bar.currentTime)
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.ws); font.weight: Font.Medium; color: Theme.colors.fg
                        scale: Config.hoverEffect ? (clkm.pressed ? 0.94 : clkm.containsMouse ? 1.08 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    MouseArea {
                        id: clkm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("clock", m.button, "calendar", "timer", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wMedia
                MediaScroller {
                    readonly property real ws: Config.widgetScale("media")
                    readonly property real isc: ws * Config.widgetIconScale("media")
                    visible: Config.showMedia && mediaState.active && mediaState.title !== ""
                    media: mediaState
                    showArt: Config.widgetOpt("media", "showArt", true)
                    maxWidth: Math.round(140 * bar.barScale * ws)
                    scrollGap: Math.round(20 * bar.barScale * ws)
                    scrollSpeed: 36 * bar.barScale
                    artSize: Math.round(14 * bar.barScale * isc)
                    fontSize: Math.round(bar.fontPx * ws)
                    iconGap: Math.round(bar.iconGap * ws)
                    onPanelRequested: bar.togglePanel("media")
                    onClickedButton: btn => bar.handleWidgetClick("media", btn, "playpause", "media", "media-big", mapToItem(null, width / 2, 0).x)
                }
            }

            Component {
                id: wNetwork
                Item {
                    readonly property real ws: Config.widgetScale("network")
                    readonly property real isc: ws * Config.widgetIconScale("network")
                    implicitWidth: wr.implicitWidth; implicitHeight: wr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && wm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (wm.pressed ? 0.92 : wm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: wr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (wm.pressed ? 0.92 : wm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: wifiState.vpnConnected ? String.fromCodePoint(0xF0498) : wifiState.icon
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc)
                            color: wifiState.connected ? Theme.colors.fg : Theme.colors.muted
                        }
                        Text {
                            visible: Config.widgetOpt("network", "showSsid", true) && wifiState.connected && wifiState.ssid !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: wifiState.ssid
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg
                        }
                    }
                    MouseArea {
                        id: wm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("network", m.button, "wifi", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wBattery
                Item {
                    readonly property real ws: Config.widgetScale("battery")
                    readonly property real isc: ws * Config.widgetIconScale("battery")
                    visible: Config.showBattery && stats.hasBattery
                    implicitWidth: batR.implicitWidth; implicitHeight: batR.implicitHeight
                    readonly property color batColor: (stats.battery <= 15 && !stats.charging) ? Theme.colors.crit : stats.charging ? Theme.colors.good : Theme.colors.fg
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && batM.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (batM.pressed ? 0.92 : batM.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: batR; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (batM.pressed ? 0.92 : batM.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: stats.charging ? "\uF0E7" : stats.battery >= 90 ? "\uF240" : stats.battery >= 65 ? "\uF241" : stats.battery >= 40 ? "\uF242" : stats.battery >= 15 ? "\uF243" : "\uF244"
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: batColor
                        }
                        Text {
                            visible: Config.widgetOpt("battery", "showPct", true)
                            anchors.verticalCenter: parent.verticalCenter
                            text: stats.battery + "%"
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: batColor
                        }
                    }
                    MouseArea {
                        id: batM
                        anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("battery", m.button, "none", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wVolume
                Item {
                    readonly property real ws: Config.widgetScale("volume")
                    readonly property real isc: ws * Config.widgetIconScale("volume")
                    implicitWidth: vr.implicitWidth; implicitHeight: vr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && vm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (vm.pressed ? 0.92 : vm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: vr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (vm.pressed ? 0.92 : vm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: bar.muted || bar.volume === 0 ? "\uF026" : bar.volume < 50 ? "\uF027" : "\uF028"
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc)
                            color: bar.muted ? Theme.colors.crit : Theme.colors.fg
                        }
                        Text {
                            visible: Config.widgetOpt("volume", "showPct", true)
                            anchors.verticalCenter: parent.verticalCenter
                            text: bar.volume + "%"
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium
                            color: bar.muted ? Theme.colors.muted : Theme.colors.fg
                        }
                    }
                    MouseArea {
                        id: vm; property real travel: 0
                        anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("volume", m.button, "volume", "mute", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                        onWheel: event => {
                            travel += event.angleDelta.y
                            const steps = travel > 0 ? Math.floor(travel / 120) : Math.ceil(travel / 120)
                            travel -= steps * 120
                            if (steps) bar.nudgeVolume(steps)
                        }
                    }
                }
            }

            // ── NEW BAR WIDGETS ──
            Component {
                id: wNightlight
                Item {
                    readonly property real ws: Config.widgetScale("nightlight")
                    readonly property real isc: ws * Config.widgetIconScale("nightlight")
                    implicitWidth: nlr.implicitWidth; implicitHeight: nlr.implicitHeight
                    opacity: Deps.hasNightLight ? 1.0 : 0.4
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Config.nightLight ? Qt.rgba(1.0, 0.78, 0.35, 0.22) : Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.nightLight || (Config.hoverEffect && nlm.containsMouse)) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (nlm.pressed ? 0.88 : nlm.containsMouse ? 1.15 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Row {
                        id: nlr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (nlm.pressed ? 0.88 : nlm.containsMouse ? 1.15 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Config.nightLight ? "\uF186" : "\uF185"
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc)
                            color: Config.nightLight ? Theme.colors.warn : Theme.colors.fg
                            Behavior on color { ColorAnimation { duration: 160 } }
                        }
                    }
                    MouseArea {
                        id: nlm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("nightlight", m.button, "nightlight", "brightness", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                        onWheel: event => {
                            if (!Deps.hasNightLight || !Config.nightLight) return
                            const next = Math.max(2500, Math.min(6500, Config.nightLightTemp + (event.angleDelta.y > 0 ? 200 : -200)))
                            Config.set("nightLightTemp", next)
                            Compositor.applyNightLight(true, next)
                        }
                    }
                }
            }

            Component {
                id: wBrightness
                Item {
                    readonly property real ws: Config.widgetScale("brightness")
                    readonly property real isc: ws * Config.widgetIconScale("brightness")
                    visible: brightnessState.available
                    implicitWidth: brr.implicitWidth; implicitHeight: brr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && brm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (brm.pressed ? 0.92 : brm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: brr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (brm.pressed ? 0.92 : brm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "\uF185"; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: Config.nightLight ? Theme.colors.warn : Theme.colors.fg }
                        Text { visible: Config.widgetOpt("brightness", "showPct", true); anchors.verticalCenter: parent.verticalCenter; text: brightnessState.level + "%"; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg }
                    }
                    MouseArea {
                        id: brm; property real travel: 0
                        anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("brightness", m.button, "brightness", "nightlight", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                        onWheel: event => {
                            travel += event.angleDelta.y
                            const steps = travel > 0 ? Math.floor(travel / 120) : Math.ceil(travel / 120)
                            travel -= steps * 120
                            if (steps) brightnessState.nudge(steps)
                        }
                    }
                }
            }

            Component {
                id: wTimer
                Item {
                    readonly property real ws: Config.widgetScale("timer")
                    readonly property real isc: ws * Config.widgetIconScale("timer")
                    implicitWidth: tmr.implicitWidth; implicitHeight: tmr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: timerState.anyRunning ? Qt.rgba(Qt.color(Theme.colors.accent ?? "#89b4fa").r, Qt.color(Theme.colors.accent ?? "#89b4fa").g, Qt.color(Theme.colors.accent ?? "#89b4fa").b, 0.24) : Qt.rgba(1, 1, 1, 0.12)
                        opacity: (timerState.anyRunning || (Config.hoverEffect && tmm.containsMouse)) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (tmm.pressed ? 0.9 : tmm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                    }
                    Row {
                        id: tmr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (tmm.pressed ? 0.9 : tmm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "\uF2F2"; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: timerState.anyRunning ? Theme.colors.accent : Theme.colors.fg }
                        Text { visible: timerState.anyRunning; anchors.verticalCenter: parent.verticalCenter; text: timerState.barReadout; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.DemiBold; color: Theme.colors.fg }
                    }
                    MouseArea {
                        id: tmm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("timer", m.button, "timer", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wRam
                Item {
                    readonly property real ws: Config.widgetScale("ram")
                    readonly property real isc: ws * Config.widgetIconScale("ram")
                    implicitWidth: ramR.implicitWidth; implicitHeight: ramR.implicitHeight
                    readonly property string fmt: Config.widgetOpt("ram", "format", "gb")
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && ramM.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (ramM.pressed ? 0.92 : ramM.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: ramR; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (ramM.pressed ? 0.92 : ramM.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: String.fromCodePoint(0xF035B); font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: stats.memPct > 85 ? Theme.colors.crit : Theme.colors.fg }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: fmt === "pct" ? (stats.memPct + "%") : fmt === "both" ? (stats.memUsedGb.toFixed(1) + "G · " + stats.memPct + "%") : (stats.memUsedGb.toFixed(1) + "G")
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg
                        }
                    }
                    MouseArea {
                        id: ramM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("ram", m.button, "ram", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wSysmon
                Item {
                    readonly property real ws: Config.widgetScale("sysmon")
                    readonly property real isc: ws * Config.widgetIconScale("sysmon")
                    implicitWidth: smr.implicitWidth; implicitHeight: smr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && smm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (smm.pressed ? 0.9 : smm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.3 } }
                    }
                    Row {
                        id: smr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (smm.pressed ? 0.9 : smm.containsMouse ? 1.12 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.3 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: String.fromCodePoint(0xF012A); font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: Theme.colors.accent }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: Math.round(stats.cpu) + "%"; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg }
                    }
                    MouseArea {
                        id: smm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("sysmon", m.button, "sysmon", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wTemp
                Item {
                    readonly property real ws: Config.widgetScale("temp")
                    readonly property real isc: ws * Config.widgetIconScale("temp")
                    implicitWidth: tmpr.implicitWidth; implicitHeight: tmpr.implicitHeight
                    readonly property color tc: stats.tempC > 82 ? Theme.colors.crit : stats.tempC > 68 ? Theme.colors.warn : Theme.colors.fg
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && tmpm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (tmpm.pressed ? 0.92 : tmpm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: tmpr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (tmpm.pressed ? 0.92 : tmpm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: String.fromCodePoint(0xF050F); font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: tc }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: stats.tempC > 0 ? (stats.tempC + "°C") : "—"; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: tc }
                    }
                    MouseArea {
                        id: tmpm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("temp", m.button, "sysmon", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wDisk
                Item {
                    readonly property real ws: Config.widgetScale("disk")
                    readonly property real isc: ws * Config.widgetIconScale("disk")
                    implicitWidth: dskr.implicitWidth; implicitHeight: dskr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && dskm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (dskm.pressed ? 0.92 : dskm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: dskr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (dskm.pressed ? 0.92 : dskm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: String.fromCodePoint(0xF02CA); font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: stats.diskPct > 90 ? Theme.colors.crit : Theme.colors.fg }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: stats.diskPct + "%"; font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg }
                    }
                    MouseArea {
                        id: dskm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("disk", m.button, "sysmon", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wNetspeed
                Item {
                    readonly property real ws: Config.widgetScale("netspeed")
                    readonly property real isc: ws * Config.widgetIconScale("netspeed")
                    implicitWidth: nsr.implicitWidth; implicitHeight: nsr.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && nsm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (nsm.pressed ? 0.92 : nsm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: nsr; spacing: Math.round(bar.iconGap * parent.ws)
                        scale: Config.hoverEffect ? (nsm.pressed ? 0.92 : nsm.containsMouse ? 1.1 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: String.fromCodePoint(0xF06F3); font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.parent.isc); color: Theme.colors.accent }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "↓" + stats.formatSpeed(stats.netDownKbs); font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.fontPx * parent.parent.ws); font.weight: Font.Medium; color: Theme.colors.fg }
                    }
                    MouseArea {
                        id: nsm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("netspeed", m.button, "sysmon", "wifi", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wLock
                Item {
                    readonly property real isc: Config.widgetScale("lock") * Config.widgetIconScale("lock")
                    width: Math.round((bar.iconPx + 4) * isc); height: width
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && lkm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (lkm.pressed ? 0.85 : lkm.containsMouse ? 1.15 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Text {
                        anchors.centerIn: parent; text: String.fromCodePoint(0xF033E)
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.isc); color: Theme.colors.fg
                        scale: Config.hoverEffect ? (lkm.pressed ? 0.85 : lkm.containsMouse ? 1.18 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    MouseArea {
                        id: lkm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("lock", m.button, "lock", "menu", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wScreenshot
                Item {
                    readonly property real isc: Config.widgetScale("screenshot") * Config.widgetIconScale("screenshot")
                    width: Math.round((bar.iconPx + 4) * isc); height: width
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && ssm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (ssm.pressed ? 0.85 : ssm.containsMouse ? 1.15 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Text {
                        anchors.centerIn: parent; text: "\uF030"
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.isc); color: Theme.colors.fg
                        scale: Config.hoverEffect ? (ssm.pressed ? 0.85 : ssm.containsMouse ? 1.18 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    MouseArea {
                        id: ssm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("screenshot", m.button, "screenshot", "none", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }

            Component {
                id: wPower
                Item {
                    readonly property real isc: Config.widgetScale("power") * Config.widgetIconScale("power")
                    width: Math.round((bar.iconPx + 4) * isc); height: width
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3; radius: 6; color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (Config.hoverEffect && pwm.containsMouse) ? 1.0 : 0.0
                        scale: Config.hoverEffect ? (pwm.pressed ? 0.85 : pwm.containsMouse ? 1.15 : 1.0) : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Text {
                        anchors.centerIn: parent; text: String.fromCodePoint(0xF0425)
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(bar.iconPx * parent.isc); color: Theme.colors.fg
                        scale: Config.hoverEffect ? (pwm.pressed ? 0.85 : pwm.containsMouse ? 1.18 : 1.0) : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    MouseArea {
                        id: pwm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: m => bar.handleWidgetClick("power", m.button, "menu", "lock", "none", parent.mapToItem(null, parent.width / 2, 0).x)
                    }
                }
            }
        }
    }

    // 1:1 gentoolarp-shell distro-logo dropdown (anchored right below the logo)
    SystemMenu {
        id: sysMenu
        anchors.fill: parent
        topY: Config.barMarginTop + bar.barHeight + 8
        fontFamily: Theme.fontFamily
        onSystemInfo: bar.openSysInfo()
        onAppMenu: Quickshell.execDetached(["fuzzel"])
        onOpenSettings: bar.openSettings(0)
        onLockScreen: bar.lockScreen()
        onPowerAction: act => bar.triggerPowerVortex(act)
    }
}
