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

    function togglePanel(name) {
        if (name === "settings") { openSettings(0); return }
        if (name === "wallpapers") { openSettings(1); return }
        if (name === "setup") { openSetup(); return }
        if (name === "sysinfo") { openSysInfo(); return }
        if (name === "lock") { lockScreen(); return }
        if (name === "vortex-test") { triggerPowerVortex("preview"); return }
        if (name === "menu") {
            activePanel = ""
            sysMenu.toggle(logoItem.mapToItem(null, logoItem.width / 2, 0).x)
            return
        }
        sysMenu.close()
        if (activePanel === name) { activePanel = ""; return }
        const fresh = !panelOpen || morph < 0.01
        lastPanel = name
        activePanel = name
        if (fresh) {
            wifiMix.snap(); calMix.snap(); mediaMix.snap(); mediaBigMix.snap(); volMix.snap(); cpuMix.snap(); timerMix.snap()
            wSpring.snap(); hSpring.snap()
        }
        if (name === "wifi") wifiPanel.reset()
        else if (name === "calendar") calPanel.reset()
        else if (name === "media") mediaPanel.reset()
        else if (name === "media-big") mediaBigPanel.reset()
        else if (name === "volume") volumePanel.reset()
        else if (name === "cpu") cpuPanel.reset()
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
        cpuPanel.implicitHeight,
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
              : bar.lastPanel === "cpu" ? cpuPanel.implicitWidth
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
              : bar.lastPanel === "cpu" ? cpuPanel.implicitHeight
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

        Spring { id: wifiMix; target: bar.lastPanel === "wifi" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: calMix; target: bar.lastPanel === "calendar" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: mediaMix; target: bar.lastPanel === "media" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: mediaBigMix; target: bar.lastPanel === "media-big" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: volMix; target: bar.lastPanel === "volume" ? 1 : 0; omega: 22; zeta: 1 }
        Spring { id: cpuMix; target: bar.lastPanel === "cpu" ? 1 : 0; omega: 22; zeta: 1 }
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

        CpuPanel {
            id: cpuPanel
            anchors.horizontalCenter: parent.horizontalCenter
            cpu: stats.cpu
            uiScale: bar.panelScale
            scale: 0.92 + 0.08 * bar.morph
            opacity: shape.contentShown * cpuMix.value
            visible: bar.morph > 0.01 && cpuMix.value > 0.01
            enabled: bar.activePanel === "cpu"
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

            // START: session (Arch logo) + workspaces (focus_hint pills)
            Row {
                anchors.left: parent.left
                anchors.leftMargin: bar.barPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: bar.widgetGap

                Item {
                    id: logoItem
                    width: bar.logoPx; height: bar.logoPx
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: (logoMouse.containsMouse || sysMenu.opened) ? 1.0 : 0.0
                        scale: logoMouse.pressed ? 0.85 : (logoMouse.containsMouse || sysMenu.opened) ? 1.15 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    Text {
                        id: logoGlyph
                        anchors.centerIn: parent
                        text: Distro.glyph
                        font.family: Theme.fontFamily
                        font.pixelSize: bar.logoPx
                        color: Theme.colors.fg
                        scale: logoMouse.pressed ? 0.82 : (logoMouse.containsMouse || sysMenu.opened) ? 1.2 : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.8 } }
                    }
                    MouseArea {
                        id: logoMouse
                        anchors.fill: parent; anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.togglePanel("menu")
                    }
                }

                Workspaces {
                    anchors.verticalCenter: parent.verticalCenter
                    count: Config.workspaces
                    uiScale: bar.barScale
                }
            }

            // CENTER: cat + clock
            Row {
                anchors.centerIn: parent
                spacing: bar.widgetGap

                Item {
                    visible: Config.showCat
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: barCat.implicitWidth
                    implicitHeight: barCat.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: catMouse.containsMouse ? 1.0 : 0.0
                        scale: catMouse.pressed ? 0.88 : catMouse.containsMouse ? 1.18 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    CpuCat {
                        id: barCat
                        cpu: stats.cpu
                        catSize: bar.catPx
                        tint: stats.cpu > 80 ? Theme.colors.crit : stats.cpu > 50 ? Theme.colors.warn : Theme.colors.fg
                        scale: catMouse.pressed ? 0.88 : catMouse.containsMouse ? 1.18 : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                    }
                    MouseArea {
                        id: catMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.togglePanel("cpu")
                    }
                }

                Item {
                    width: clockText.implicitWidth
                    height: clockText.implicitHeight
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: clockMouse.containsMouse ? 1.0 : 0.0
                        scale: clockMouse.pressed ? 0.94 : clockMouse.containsMouse ? 1.08 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }

                    Text {
                        id: clockText
                        text: Config.clock24h
                            ? Qt.formatDateTime(bar.currentTime, "HH:mm | dddd, MMMM d")
                            : (bar.currentTime.getHours() % 12 || 12) + ":" + Qt.formatDateTime(bar.currentTime, "mm AP | dddd, MMMM d")
                        font.family: Theme.fontFamily
                        font.pixelSize: bar.fontPx
                        font.weight: Font.Medium
                        color: Theme.colors.fg
                        scale: clockMouse.pressed ? 0.94 : clockMouse.containsMouse ? 1.08 : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }

                    MouseArea {
                        id: clockMouse
                        anchors.fill: parent; anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.togglePanel("calendar")
                    }
                }

                // Live countdown / stopwatch badge when running in background
                Rectangle {
                    visible: timerState.anyRunning
                    anchors.verticalCenter: parent.verticalCenter
                    width: tBadgeRow.implicitWidth + Math.round(12 * bar.barScale)
                    height: Math.round(18 * bar.barScale)
                    radius: height / 2
                    color: Qt.rgba(Qt.color(Theme.colors.accent ?? "#89b4fa").r, Qt.color(Theme.colors.accent ?? "#89b4fa").g, Qt.color(Theme.colors.accent ?? "#89b4fa").b, 0.28)
                    border.width: 1
                    border.color: Theme.colors.accent
                    scale: tBadgeMouse.pressed ? 0.9 : tBadgeMouse.containsMouse ? 1.1 : 1.0
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }

                    Row {
                        id: tBadgeRow
                        anchors.centerIn: parent
                        spacing: Math.round(4 * bar.barScale)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uF017"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * bar.barScale)
                            color: Theme.colors.accent
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: timerState.barReadout
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * bar.barScale)
                            font.weight: Font.DemiBold
                            color: Theme.colors.fg
                        }
                    }

                    MouseArea {
                        id: tBadgeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.togglePanel("timer")
                    }
                }
            }

            // END: media, network (+ Mullvad shield), battery, volume
            Row {
                anchors.right: parent.right
                anchors.rightMargin: bar.barPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: bar.widgetGap

                MediaScroller {
                    visible: Config.showMedia && mediaState.active && mediaState.title !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    media: mediaState
                    maxWidth: Math.round(140 * bar.barScale)
                    scrollGap: Math.round(20 * bar.barScale)
                    scrollSpeed: 36 * bar.barScale
                    artSize: Math.round(14 * bar.barScale)
                    fontSize: bar.fontPx
                    iconGap: bar.iconGap
                    onPanelRequested: bar.togglePanel("media")
                }

                // Network: white outline shield + SSID when Mullvad VPN is connected, wifi icon + SSID otherwise
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: wifiRow.implicitWidth
                    implicitHeight: wifiRow.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: wifiMouse.containsMouse ? 1.0 : 0.0
                        scale: wifiMouse.pressed ? 0.92 : wifiMouse.containsMouse ? 1.1 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: wifiRow
                        spacing: bar.iconGap
                        scale: wifiMouse.pressed ? 0.92 : wifiMouse.containsMouse ? 1.1 : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: wifiState.vpnConnected ? String.fromCodePoint(0xF0498) : wifiState.icon
                            font.family: Theme.fontFamily
                            font.pixelSize: bar.iconPx
                            color: wifiState.connected ? Theme.colors.fg : Theme.colors.muted
                        }
                        Text {
                            visible: wifiState.connected && wifiState.ssid !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: wifiState.ssid
                            font.family: Theme.fontFamily
                            font.pixelSize: bar.fontPx
                            font.weight: Font.Medium
                            color: Theme.colors.fg
                        }
                    }
                    MouseArea {
                        id: wifiMouse
                        anchors.fill: parent; anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.togglePanel("wifi")
                    }
                }

                // Battery (flat, no glow)
                Row {
                    visible: Config.showBattery && stats.hasBattery
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: bar.iconGap
                    readonly property color batColor: (stats.battery <= 15 && !stats.charging) ? Theme.colors.crit : stats.charging ? Theme.colors.good : Theme.colors.fg
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: stats.charging ? "\uF0E7" : stats.battery >= 90 ? "\uF240" : stats.battery >= 65 ? "\uF241" : stats.battery >= 40 ? "\uF242" : stats.battery >= 15 ? "\uF243" : "\uF244"
                        font.family: Theme.fontFamily; font.pixelSize: bar.iconPx; color: parent.batColor
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: stats.battery + "%"
                        font.family: Theme.fontFamily; font.pixelSize: bar.fontPx; font.weight: Font.Medium; color: parent.batColor
                    }
                }

                // Volume (left-click morphs to slider panel, right-click mutes, scroll adjusts)
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: volRow.implicitWidth
                    implicitHeight: volRow.implicitHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -4; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.12)
                        opacity: volMouse.containsMouse ? 1.0 : 0.0
                        scale: volMouse.pressed ? 0.92 : volMouse.containsMouse ? 1.12 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    }
                    Row {
                        id: volRow
                        spacing: bar.iconGap
                        scale: volMouse.pressed ? 0.92 : volMouse.containsMouse ? 1.12 : 1.0
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: bar.muted || bar.volume === 0 ? "\uF026" : bar.volume < 50 ? "\uF027" : "\uF028"
                            font.family: Theme.fontFamily; font.pixelSize: bar.iconPx
                            color: bar.muted ? Theme.colors.crit : Theme.colors.fg
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: bar.volume + "%"
                            font.family: Theme.fontFamily; font.pixelSize: bar.fontPx; font.weight: Font.Medium
                            color: bar.muted ? Theme.colors.muted : Theme.colors.fg
                        }
                    }
                    MouseArea {
                        id: volMouse
                        property real travel: 0
                        anchors.fill: parent; anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) bar.toggleMute()
                            else bar.togglePanel("volume")
                        }
                        onWheel: event => {
                            travel += event.angleDelta.y
                            const steps = travel > 0 ? Math.floor(travel / 120) : Math.ceil(travel / 120)
                            travel -= steps * 120
                            if (steps) bar.nudgeVolume(steps)
                        }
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
        onOpenTimer: bar.togglePanel("timer")
        onLockScreen: bar.lockScreen()
        onPowerAction: act => bar.triggerPowerVortex(act)
    }
}
