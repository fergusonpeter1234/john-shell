import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// Comprehensive lightweight system telemetry:
// CPU % + history, RAM GB/% + history, CPU temp, GPU %, Disk %, Net Down/Up KB/s, and Battery.
Scope {
    id: root

    property real cpu: 0
    property real prevTotal: 0
    property real prevIdle: 0

    property real memUsedGb: 0
    property real memTotalGb: 0
    property int memPct: 0

    property int tempC: 0
    property int gpuPct: -1
    property int diskPct: 0
    property real diskUsedGb: 0
    property real diskTotalGb: 0

    property real netDownKbs: 0
    property real netUpKbs: 0
    property double _prevRx: -1
    property double _prevTx: -1
    property double _prevNetTs: 0

    // 24-sample sparkline ring buffers for the riced System Monitor
    property var cpuHistory: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
    property var ramHistory: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat !== null && bat.isLaptopBattery
    readonly property int battery: hasBattery ? Math.round(bat.percentage * 100) : 0
    readonly property bool charging: hasBattery && (bat.state === UPowerDeviceState.Charging || bat.state === UPowerDeviceState.FullyCharged)

    function formatSpeed(kbs) {
        if (kbs >= 1024) return (kbs / 1024).toFixed(1) + "M"
        if (kbs >= 10) return Math.round(kbs) + "K"
        return kbs.toFixed(1) + "K"
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        printErrors: false
        onLoaded: {
            const first = text().split("\n")[0] || ""
            const parts = first.trim().split(/\s+/)
            if (parts[0] !== "cpu" || parts.length < 5) return
            const nums = parts.slice(1).map(n => parseFloat(n) || 0)
            const idle = nums[3] + (nums[4] || 0)
            const total = nums.reduce((a, b) => a + b, 0)
            if (root.prevTotal > 0 && total > root.prevTotal) {
                const dt = total - root.prevTotal
                const di = idle - root.prevIdle
                const val = Math.max(0, Math.min(100, (1 - di / dt) * 100))
                root.cpu = val
                const h = root.cpuHistory.slice(1)
                h.push(val)
                root.cpuHistory = h
            }
            root.prevTotal = total
            root.prevIdle = idle
        }
    }

    FileView {
        id: memFile
        path: "/proc/meminfo"
        printErrors: false
        onLoaded: {
            const txt = text()
            const mt = txt.match(/^MemTotal:\s+(\d+)/m)
            const ma = txt.match(/^MemAvailable:\s+(\d+)/m)
            if (!mt || !ma) return
            const totalKb = parseFloat(mt[1]) || 1
            const availKb = parseFloat(ma[1]) || 0
            const usedKb = Math.max(0, totalKb - availKb)
            root.memTotalGb = Math.round((totalKb / 1048576) * 10) / 10
            root.memUsedGb = Math.round((usedKb / 1048576) * 10) / 10
            root.memPct = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100)))
            const h = root.ramHistory.slice(1)
            h.push(root.memPct)
            root.ramHistory = h
        }
    }

    FileView {
        id: netFile
        path: "/proc/net/dev"
        printErrors: false
        onLoaded: {
            let rx = 0, tx = 0
            for (const line of text().split("\n")) {
                const m = line.match(/^\s*([^:]+):\s*(.+)$/)
                if (!m) continue
                const iface = m[1].trim()
                if (iface === "lo" || iface.startsWith("wg") || iface.startsWith("docker") || iface.startsWith("veth")) continue
                const cols = m[2].trim().split(/\s+/)
                if (cols.length >= 9) {
                    rx += parseFloat(cols[0]) || 0
                    tx += parseFloat(cols[8]) || 0
                }
            }
            const now = Date.now()
            if (root._prevRx >= 0 && now > root._prevNetTs) {
                const dtSec = (now - root._prevNetTs) / 1000
                root.netDownKbs = Math.max(0, (rx - root._prevRx) / 1024 / dtSec)
                root.netUpKbs = Math.max(0, (tx - root._prevTx) / 1024 / dtSec)
            }
            root._prevRx = rx
            root._prevTx = tx
            root._prevNetTs = now
        }
    }

    Process {
        id: sensorProc
        command: [
            "sh", "-c",
            "T=0; for p in /sys/class/hwmon/hwmon*/temp1_input /sys/class/thermal/thermal_zone*/temp; do " +
            "  [ -r \"$p\" ] && v=$(cat \"$p\" 2>/dev/null) && [ \"${v:-0}\" -gt 10000 ] && [ \"$v\" -lt 125000 ] && T=$((v / 1000)) && break; " +
            "done; " +
            "G=-1; for g in /sys/class/drm/card*/device/gpu_busy_percent; do " +
            "  [ -r \"$g\" ] && G=$(cat \"$g\" 2>/dev/null) && break; " +
            "done; " +
            "printf '%s|%s\\n' \"$T\" \"$G\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length >= 2) {
                    root.tempC = parseInt(p[0], 10) || 0
                    const g = parseInt(p[1], 10)
                    root.gpuPct = isNaN(g) ? -1 : g
                }
            }
        }
    }

    Process {
        id: diskProc
        command: ["sh", "-c", "df -B1 / 2>/dev/null | awk 'NR==2 {print $2\"|\"$3\"|\"$5}'"]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length >= 3) {
                    root.diskTotalGb = Math.round(((parseFloat(p[0]) || 0) / 1073741824) * 10) / 10
                    root.diskUsedGb = Math.round(((parseFloat(p[1]) || 0) / 1073741824) * 10) / 10
                    root.diskPct = parseInt(p[2], 10) || 0
                }
            }
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: {
            statFile.reload()
            memFile.reload()
            netFile.reload()
            if (!sensorProc.running) sensorProc.running = true
        }
    }

    Timer {
        interval: 30000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!diskProc.running) diskProc.running = true
    }
}
