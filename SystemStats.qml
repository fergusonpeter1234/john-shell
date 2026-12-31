import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// Lightweight CPU % (from /proc/stat) and battery state (from UPower). Zero external processes.
Scope {
    id: root

    property real cpu: 0
    property real prevTotal: 0
    property real prevIdle: 0
    property real memUsedGb: 0
    property int memPct: 0

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat !== null && bat.isLaptopBattery
    readonly property int battery: hasBattery ? Math.round(bat.percentage * 100) : 0
    readonly property bool charging: hasBattery && (bat.state === UPowerDeviceState.Charging || bat.state === UPowerDeviceState.FullyCharged)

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
                root.cpu = Math.max(0, Math.min(100, (1 - di / dt) * 100))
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
            root.memUsedGb = Math.round((usedKb / 1048576) * 10) / 10
            root.memPct = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100)))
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
        }
    }
}
