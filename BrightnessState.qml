import QtQuick
import Quickshell
import Quickshell.Io

// Minimal backlight controller using /sys/class/backlight directly (no Python daemon).
Scope {
    id: root

    property bool available: false
    property int level: 0
    property string devPath: ""
    property int maxBrightness: 1

    function refresh() {
        readProc.running = true
    }

    function nudge(steps) {
        if (!available || !devPath) return
        const next = Math.max(5, Math.min(100, level + steps * 5))
        set(next)
    }

    function set(pct) {
        if (!available || !devPath) return
        const clamped = Math.max(1, Math.min(100, Math.round(pct)))
        const raw = Math.max(1, Math.round(maxBrightness * clamped / 100))
        level = clamped
        setProc.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2/brightness\" 2>/dev/null || (command -v brightnessctl >/dev/null && brightnessctl -q s \"$3%\")", "bl", String(raw), devPath, String(clamped)]
        setProc.running = true
    }

    Process {
        id: readProc
        command: ["sh", "-c", "d=$(ls -d /sys/class/backlight/* 2>/dev/null | head -n 1); [ -n \"$d\" ] && echo \"$d|$(cat \"$d/brightness\")|$(cat \"$d/max_brightness\")\""]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length !== 3) return
                const cur = parseFloat(p[1]) || 0
                const mx = Math.max(1, parseFloat(p[2]) || 1)
                root.devPath = p[0]
                root.maxBrightness = mx
                root.level = Math.round(cur * 100 / mx)
                root.available = true
            }
        }
    }

    Process { id: setProc }

    Timer {
        interval: 4000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
