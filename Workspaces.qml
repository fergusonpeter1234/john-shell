import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland

// Customizable workspace widget supporting two styles (Config.workspaceStyle):
//   - "pills": classic minimal Noctalia focus_hint pills (no icons)
//   - "active-icon": inactive workspaces stay as minimal pills; ONLY the active workspace
//     expands to show the focused window's icon + small workspace number (updates live).
Row {
    id: root

    property int count: 9
    property real uiScale: 1.0
    property real iconScale: 1.0
    property string style: Config.workspaceStyle

    signal clickedButton(int button, real anchorX)

    spacing: Math.round(5 * uiScale)

    // workspaceId -> most recently focused window class
    property var wsClassMap: ({})

    readonly property int activeWsId: Compositor.isHyprland
        ? (Hyprland.focusedWorkspace?.id ?? 1)
        : Compositor.activeWorkspace

    // Base workspaces [1..count], plus a temporary trailing slot if activeWsId > count
    readonly property var visibleWorkspaces: {
        const arr = []
        for (let i = 1; i <= root.count; i++) arr.push(i)
        if (root.activeWsId > root.count) arr.push(root.activeWsId)
        return arr
    }

    function refreshClasses() {
        const best = {}
        const tops = Hyprland.toplevels.values
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i]
            const wsId = t.workspace?.id ?? -1
            if (wsId < 1) continue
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
        enabled: Compositor.isHyprland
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
        running: Compositor.isHyprland
        triggeredOnStart: true
        onTriggered: {
            Hyprland.refreshToplevels()
            root.refreshClasses()
        }
    }

    Repeater {
        model: root.visibleWorkspaces

        Rectangle {
            id: pill
            required property int modelData
            readonly property int wsId: modelData
            readonly property bool active: root.activeWsId === wsId
            readonly property string appClass: Compositor.isHyprland
                ? (root.wsClassMap[wsId] ?? "")
                : (Compositor.occupiedMap[String(wsId)] ?? "")
            readonly property bool occupied: appClass !== ""
            readonly property bool showActiveBadge: root.style === "active-icon" && active && occupied
            readonly property string iconSource: showActiveBadge ? root.resolveIconSource(appClass) : ""

            anchors.verticalCenter: parent.verticalCenter
            height: showActiveBadge ? Math.round(18 * root.uiScale) : Math.max(5, Math.round(7 * root.uiScale))
            width: showActiveBadge
                ? (badgeRow.implicitWidth + Math.round(10 * root.uiScale))
                : Math.round((active ? 19 : (occupied ? 10.5 : 7)) * root.uiScale)
            radius: showActiveBadge ? Math.round(6 * root.uiScale) : height / 2
            color: showActiveBadge
                ? Qt.rgba(Qt.color(Theme.colors.accent).r, Qt.color(Theme.colors.accent).g, Qt.color(Theme.colors.accent).b, 0.32)
                : active
                  ? Theme.colors.accent
                  : occupied
                    ? Qt.rgba(Qt.color(Theme.colors.fg).r, Qt.color(Theme.colors.fg).g, Qt.color(Theme.colors.fg).b, 0.52)
                    : Qt.rgba(Qt.color(Theme.colors.fg).r, Qt.color(Theme.colors.fg).g, Qt.color(Theme.colors.fg).b, 0.22)
            border.width: showActiveBadge ? 1 : 0
            border.color: Theme.colors.accent
            scale: Config.hoverEffect ? (wsMouse.pressed ? 0.88 : wsMouse.containsMouse ? (pill.showActiveBadge ? 1.12 : 1.25) : 1.0) : 1.0

            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 160 } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }

            // Unclipped luminous halo behind active & occupied workspaces (follows live Theme.colors.accent)
            Rectangle {
                visible: pill.active || pill.occupied
                anchors.centerIn: parent
                width: parent.width + (pill.active ? 6 : 2)
                height: parent.height + (pill.active ? 6 : 2)
                radius: height / 2
                color: Theme.colors.accent
                opacity: pill.active ? 0.78 : 0.38
                z: -1
                Behavior on color { ColorAnimation { duration: 240 } }
                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 1.0
                    blurMax: pill.active ? 26 : 16
                    autoPaddingEnabled: true
                }
            }

            Row {
                id: badgeRow
                visible: pill.showActiveBadge
                anchors.centerIn: parent
                spacing: Math.round(4 * root.uiScale)

                Item {
                    width: Math.round(12 * root.uiScale * root.iconScale)
                    height: width
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        id: appImg
                        visible: pill.iconSource !== "" && status === Image.Ready
                        anchors.fill: parent
                        source: pill.iconSource
                        sourceSize.width: 32
                        sourceSize.height: 32
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Text {
                        visible: !appImg.visible
                        anchors.centerIn: parent
                        text: root.fallbackGlyph(pill.appClass)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(10 * root.uiScale * root.iconScale)
                        color: Theme.colors.fg
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(pill.wsId)
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(9 * root.uiScale)
                    font.weight: Font.DemiBold
                    color: Theme.colors.fg
                }
            }

            MouseArea {
                id: wsMouse
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.LeftButton && Config.widgetOpt("workspaces", "leftClick", "default") === "default") {
                        Compositor.focusWorkspace(pill.wsId)
                    } else {
                        root.clickedButton(mouse.button, pill.mapToItem(null, pill.width / 2, 0).x)
                    }
                }
            }
        }
    }
}
