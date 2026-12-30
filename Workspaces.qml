import QtQuick
import Quickshell
import Quickshell.Hyprland

// Noctalia-style pill workspaces with live active-window app icons per workspace.
// Empty workspaces show a clean dot/pill with no icon; occupied workspaces show the
// icon of the currently focused (or most recently focused) window on that workspace,
// updating immediately as you switch windows within the workspace.
Row {
    id: root

    property int count: 9
    property real uiScale: 1.0

    spacing: Math.round(5 * uiScale)

    // Map of workspaceId -> most recently focused window class (refreshed live on Hyprland events)
    property var wsClassMap: ({})

    function refreshClasses() {
        const best = {}
        const tops = Hyprland.toplevels.values
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i]
            const wsId = t.workspace?.id ?? -1
            if (wsId < 1 || wsId > root.count) continue
            const ipc = t.lastIpcObject
            const cls = (ipc?.class || ipc?.initialClass || t.wayland?.appId || "").trim()
            if (!cls) continue
            const hist = (ipc && ipc.focusHistoryID !== undefined) ? ipc.focusHistoryID : 9999
            const active = t.activated === true
            const prev = best[wsId]
            if (!prev || active || (!prev.active && hist < prev.hist)) {
                best[wsId] = { cls: cls, hist: hist, active: active }
            }
        }
        const out = {}
        for (const k in best) out[k] = best[k].cls
        root.wsClassMap = out
    }

    function resolveIconSource(cls) {
        if (!cls) return ""
        const entry = DesktopEntries.heuristicLookup(cls)
        if (entry && entry.icon) {
            const p = Quickshell.iconPath(entry.icon, true)
            if (p) return p
        }
        const lower = cls.toLowerCase()
        const aliases = {
            "zen": "zen-browser",
            "vesktop": "vesktop",
            "org.signal.signal": "signal-desktop",
            "com.t3tools.t3code": "code",
            "foot": "foot",
            "freetube": "freetube"
        }
        const tryNames = [cls, lower, aliases[lower] || ""]
        for (let i = 0; i < tryNames.length; i++) {
            if (!tryNames[i]) continue
            const p = Quickshell.iconPath(tryNames[i], true)
            if (p) return p
        }
        return ""
    }

    function fallbackGlyph(cls) {
        const s = (cls || "").toLowerCase()
        if (s.includes("foot") || s.includes("kitty") || s.includes("alacritty") || s.includes("ghostty") || s.includes("term") || s.includes("wezterm")) return "\uF120"
        if (s.includes("zen") || s.includes("firefox") || s.includes("chrom") || s.includes("brave") || s.includes("vivaldi")) return "\uF269"
        if (s.includes("vesktop") || s.includes("discord") || s.includes("signal") || s.includes("telegram") || s.includes("slack")) return "\uF086"
        if (s.includes("freetube") || s.includes("mpv") || s.includes("vlc") || s.includes("obs")) return "\uF144"
        if (s.includes("code") || s.includes("nvim") || s.includes("vim") || s.includes("cursor")) return "\uF121"
        if (s.includes("spotify") || s.includes("music")) return "\uF001"
        if (s.includes("qbit") || s.includes("torrent")) return "\uF019"
        if (s.includes("thunar") || s.includes("dolphin") || s.includes("nautilus") || s.includes("files")) return "\uF07B"
        return "\uF2D0"
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name
            if (n === "activewindow" || n === "activewindowv2" || n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2" || n === "workspace" || n === "workspacev2") {
                Hyprland.refreshToplevels()
                Qt.callLater(root.refreshClasses)
            }
        }
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: {
            Hyprland.refreshToplevels()
            root.refreshClasses()
        }
    }

    Repeater {
        model: root.count

        Rectangle {
            id: pill
            required property int index
            readonly property int wsId: index + 1
            readonly property bool active: (Hyprland.focusedWorkspace?.id ?? -1) === wsId
            readonly property string appClass: root.wsClassMap[wsId] ?? ""
            readonly property bool occupied: appClass !== ""
            readonly property string iconSource: occupied ? root.resolveIconSource(appClass) : ""

            anchors.verticalCenter: parent.verticalCenter
            height: occupied ? Math.round(18 * root.uiScale) : Math.max(6, Math.round(7 * root.uiScale))
            width: occupied
                ? Math.round((active ? 28 : 22) * root.uiScale)
                : Math.round((active ? 19 : 7) * root.uiScale)
            radius: occupied ? Math.round(6 * root.uiScale) : height / 2
            color: active
                ? (occupied ? Qt.rgba(Qt.color(Theme.colors.accent).r, Qt.color(Theme.colors.accent).g, Qt.color(Theme.colors.accent).b, 0.35) : Theme.colors.accent)
                : occupied
                  ? Qt.rgba(Qt.color(Theme.colors.fg).r, Qt.color(Theme.colors.fg).g, Qt.color(Theme.colors.fg).b, 0.12)
                  : Qt.rgba(Qt.color(Theme.colors.fg).r, Qt.color(Theme.colors.fg).g, Qt.color(Theme.colors.fg).b, 0.24)
            border.width: (occupied && active) ? 1 : 0
            border.color: Theme.colors.accent

            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 160 } }

            Image {
                id: appImg
                visible: pill.occupied && pill.iconSource !== "" && status === Image.Ready
                anchors.centerIn: parent
                width: Math.round(13 * root.uiScale)
                height: width
                source: pill.iconSource
                sourceSize.width: 32
                sourceSize.height: 32
                fillMode: Image.PreserveAspectFit
                smooth: true
                opacity: pill.active ? 1.0 : 0.78
            }

            Text {
                visible: pill.occupied && !appImg.visible
                anchors.centerIn: parent
                text: root.fallbackGlyph(pill.appClass)
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(11 * root.uiScale)
                color: pill.active ? Theme.colors.fg : Theme.colors.muted
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -3
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch("workspace " + pill.wsId)
            }
        }
    }
}
