pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Cross-compositor abstraction supporting Hyprland, Niri, and MangoWC (mango).
// Detects the active Wayland compositor automatically and provides unified
// workspace switching, active-window tracking, logout, cursor, and display scaling.
QtObject {
    id: root

    readonly property bool isHyprland: (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "") !== ""
    readonly property bool isNiri: !isHyprland && (Quickshell.env("NIRI_SOCKET") ?? "") !== ""
    readonly property bool isMango: !isHyprland && !isNiri
    readonly property string name: isHyprland ? "hyprland" : isNiri ? "niri" : "mango"

    // Unified workspace state for Niri & MangoWC (Hyprland uses native Quickshell.Hyprland)
    property int activeWorkspace: 1
    property var occupiedMap: ({})     // wsId -> appClass
    property bool hasFullscreen: false

    function focusWorkspace(num) {
        if (isHyprland) {
            Hyprland.dispatch("workspace " + num)
        } else if (isNiri) {
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(num)])
        } else {
            // MangoWC uses mmsg (dwl/mango IPC) with tag bitmask or tag index
            Quickshell.execDetached(["sh", "-c", "command -v mmsg >/dev/null && mmsg -t " + num + " || true"])
        }
    }

    function focusEmptyWorkspace() {
        if (isHyprland) {
            Hyprland.dispatch("workspace empty")
        } else if (isNiri) {
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace-down"])
        } else {
            focusWorkspace(9)
        }
    }

    function logout() {
        if (isHyprland) {
            Quickshell.execDetached(["hyprctl", "dispatch", "exit"])
        } else if (isNiri) {
            Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"])
        } else {
            Quickshell.execDetached(["sh", "-c", "command -v mmsg >/dev/null && mmsg -d quit || pkill -x mango"])
        }
    }

    function setCursor(theme, size) {
        if (!theme) return
        const sz = Math.max(12, Math.min(64, Math.round(size || 24)))
        if (isHyprland) {
            Quickshell.execDetached(["hyprctl", "setcursor", theme, String(sz)])
        }
        // Also update GTK/XCursor for Niri, MangoWC, and GTK apps
        Quickshell.execDetached([
            "sh", "-c",
            "command -v gsettings >/dev/null && gsettings set org.gnome.desktop.interface cursor-theme \"$1\" && gsettings set org.gnome.desktop.interface cursor-size \"$2\" || true",
            "cur", theme, String(sz)
        ])
    }

    function setDpi(dpi) {
        const val = Math.max(72, Math.min(240, Math.round(dpi || 96)))
        const scale = Math.round((val / 96.0) * 100) / 100
        Quickshell.execDetached([
            "sh", "-c",
            "command -v gsettings >/dev/null && gsettings set org.gnome.desktop.interface text-scaling-factor \"$1\" || true",
            "dpi", String(scale)
        ])
    }

    // Polling bridge for Niri / MangoWC (idle & inactive on Hyprland)
    property Process pollProc: Process {
        command: root.isNiri
            ? ["sh", "-c", "python3 -c 'import json,subprocess\nws=json.loads(subprocess.check_output([\"niri\",\"msg\",\"-j\",\"workspaces\"]))\nwin=json.loads(subprocess.check_output([\"niri\",\"msg\",\"-j\",\"windows\"]))\nact=next((w[\"idx\"] for w in ws if w.get(\"is_focused\")),1)\nid_to_idx={w[\"id\"]:w[\"idx\"] for w in ws}\nocc={}\nfor c in win:\n  idx=id_to_idx.get(c.get(\"workspace_id\"))\n  if idx: occ[str(idx)]=c.get(\"app_id\") or \"window\"\nprint(json.dumps({\"active\":act,\"occ\":occ}))'"]
            : ["sh", "-c", "command -v mmsg >/dev/null && mmsg -g -t 2>/dev/null | head -n 5 || true"]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => pollProc.buf += d }
        onStarted: buf = ""
        onExited: code => {
            if (code !== 0 || !buf.trim()) return
            if (root.isNiri) {
                try {
                    const data = JSON.parse(buf)
                    root.activeWorkspace = data.active || 1
                    root.occupiedMap = data.occ || ({})
                } catch (e) {}
            } else if (root.isMango) {
                // Parse mmsg tag output: `<monitor> tag <num> <state> <clients> <focused>`
                const occ = {}
                for (const line of buf.split("\n")) {
                    const p = line.trim().split(/\s+/)
                    if (p.length >= 6 && p[1] === "tag") {
                        const idx = parseInt(p[2]) || 0
                        const state = parseInt(p[3]) || 0
                        const clients = parseInt(p[4]) || 0
                        if (idx > 0 && state === 1) root.activeWorkspace = idx
                        if (idx > 0 && clients > 0) occ[String(idx)] = "window"
                    }
                }
                root.occupiedMap = occ
            }
        }
    }

    property Timer pollTimer: Timer {
        interval: 600
        repeat: true
        running: !root.isHyprland
        triggeredOnStart: true
        onTriggered: if (!root.pollProc.running) root.pollProc.running = true
    }
}
