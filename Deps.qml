pragma Singleton
import QtQuick
import Quickshell.Io

// Single-shot startup probe of optional external packages/binaries.
// Features whose dependency is missing grey out and display "Install <pkg> to use".
QtObject {
    id: root

    property bool ready: false
    property bool hasNmcli: true
    property bool hasMullvad: true
    property bool hasCava: true
    property bool hasFuzzel: true
    property bool hasFfmpeg: true
    property bool hasHyprsunset: true
    property bool hasWlsunset: true
    property bool hasGammastep: true
    property bool hasWlrRandr: true
    property bool hasMmsg: true
    property bool hasGsettings: true
    property bool hasNotifySend: true
    property bool hasWlCopy: true
    property bool hasMpvpaper: true
    property bool hasAwww: false
    property bool hasSwaybg: false
    property bool hasQtMultimedia: true

    readonly property bool hasWallpaperBackend: hasMpvpaper || hasAwww || hasSwaybg || hasQtMultimedia
    readonly property bool hasVideoWallpaperBackend: hasMpvpaper || hasQtMultimedia

    readonly property bool hasNightLight: Compositor.isHyprland
        ? (hasHyprsunset || hasWlsunset || hasGammastep)
        : (hasWlsunset || hasGammastep || hasHyprsunset)
    readonly property string nightLightPkg: Compositor.isHyprland ? "hyprsunset" : "wlsunset or gammastep"

    readonly property bool hasBlurBackend: Compositor.isHyprland || Compositor.isNiri || (Compositor.isMango && hasMmsg)
    readonly property bool hasDisplayScale: Compositor.isHyprland || Compositor.isNiri || (Compositor.isMango && hasWlrRandr)
    readonly property bool hasWindowControls: Compositor.isHyprland || Compositor.isNiri || (Compositor.isMango && hasMmsg)

    function refresh() {
        if (!probe.running) probe.running = true
    }

    property Process probe: Process {
        running: true
        command: [
            "sh", "-c",
            "export PATH=\"$HOME/.local/bin:/usr/local/bin:$PATH\"; " +
            "for b in nmcli mullvad cava fuzzel ffmpeg hyprsunset wlsunset gammastep wlr-randr mmsg gsettings notify-send wl-copy mpvpaper awww swww swaybg; do " +
            "  command -v \"$b\" >/dev/null 2>&1 && printf '%s=1\\n' \"$b\" || printf '%s=0\\n' \"$b\"; " +
            "done; " +
            "qtm=0; for d in /usr/lib/qt6/qml /usr/lib64/qt6/qml /usr/lib/*/qt6/qml; do [ -d \"$d/QtMultimedia\" ] && qtm=1; done; " +
            "if [ \"$qtm\" = \"0\" ] && command -v qmake6 >/dev/null 2>&1; then qd=$(qmake6 -query QT_INSTALL_QML 2>/dev/null); [ -d \"$qd/QtMultimedia\" ] && qtm=1; fi; " +
            "printf 'qtmultimedia=%s\\n' \"$qtm\""
        ]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => probe.buf += d }
        onStarted: buf = ""
        onExited: {
            const map = {}
            for (const line of buf.split("\n")) {
                const idx = line.indexOf("=")
                if (idx > 0) map[line.slice(0, idx).trim()] = line.slice(idx + 1).trim() === "1"
            }
            if ("nmcli" in map) root.hasNmcli = map["nmcli"]
            if ("mullvad" in map) root.hasMullvad = map["mullvad"]
            if ("cava" in map) root.hasCava = map["cava"]
            if ("fuzzel" in map) root.hasFuzzel = map["fuzzel"]
            if ("ffmpeg" in map) root.hasFfmpeg = map["ffmpeg"]
            if ("hyprsunset" in map) root.hasHyprsunset = map["hyprsunset"]
            if ("wlsunset" in map) root.hasWlsunset = map["wlsunset"]
            if ("gammastep" in map) root.hasGammastep = map["gammastep"]
            if ("wlr-randr" in map) root.hasWlrRandr = map["wlr-randr"]
            if ("mmsg" in map) root.hasMmsg = map["mmsg"]
            if ("gsettings" in map) root.hasGsettings = map["gsettings"]
            if ("notify-send" in map) root.hasNotifySend = map["notify-send"]
            if ("wl-copy" in map) root.hasWlCopy = map["wl-copy"]
            if ("mpvpaper" in map) root.hasMpvpaper = map["mpvpaper"]
            if ("awww" in map || "swww" in map) root.hasAwww = Boolean(map["awww"] || map["swww"])
            if ("swaybg" in map) root.hasSwaybg = map["swaybg"]
            if ("qtmultimedia" in map) root.hasQtMultimedia = map["qtmultimedia"]
            root.ready = true
        }
    }
}
