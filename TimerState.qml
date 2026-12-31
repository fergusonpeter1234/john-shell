import QtQuick
import Quickshell

// Background state for Timer (countdown) & Stopwatch (count-up with laps).
// Runs a lightweight Timer ONLY while actively ticking (0% idle CPU when stopped).
Item {
    id: root

    property string mode: "timer"           // "timer" or "stopwatch"
    property string label: ""

    // Countdown state (milliseconds)
    property int totalMs: 5 * 60 * 1000
    property int remainingMs: 5 * 60 * 1000
    property bool timerRunning: false
    property bool timerFinished: false

    // Stopwatch state (milliseconds)
    property int swElapsedMs: 0
    property bool swRunning: false
    property var laps: []                   // [{ num, splitMs, totalMs }]
    property int lastLapMs: 0

    property double _lastTick: 0

    readonly property bool anyRunning: timerRunning || swRunning
    readonly property real progress: totalMs > 0 ? Math.max(0, Math.min(1, remainingMs / totalMs)) : 0
    readonly property string barReadout: timerRunning
        ? formatCountdown(remainingMs)
        : swRunning
          ? formatStopwatch(swElapsedMs, false)
          : ""

    signal completed(string title, string detail)

    function formatCountdown(ms) {
        const totalSec = Math.ceil(Math.max(0, ms) / 1000)
        const h = Math.floor(totalSec / 3600)
        const m = Math.floor((totalSec % 3600) / 60)
        const s = totalSec % 60
        const mm = String(m).padStart(2, "0")
        const ss = String(s).padStart(2, "0")
        return h > 0 ? (String(h).padStart(2, "0") + ":" + mm + ":" + ss) : (mm + ":" + ss)
    }

    function formatStopwatch(ms, tenths) {
        const clamped = Math.max(0, ms)
        const totalSec = Math.floor(clamped / 1000)
        const h = Math.floor(totalSec / 3600)
        const m = Math.floor((totalSec % 3600) / 60)
        const s = totalSec % 60
        const d = Math.floor((clamped % 1000) / 100)
        const base = (h > 0 ? String(h).padStart(2, "0") + ":" : "")
            + String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0")
        return tenths ? (base + "." + d) : base
    }

    function setDurationSeconds(sec) {
        const s = Math.max(1, Math.min(24 * 3600, Math.round(sec)))
        timerRunning = false
        timerFinished = false
        totalMs = s * 1000
        remainingMs = totalMs
    }

    function adjustSeconds(deltaSec) {
        const next = Math.max(5000, Math.min(24 * 3600 * 1000, remainingMs + deltaSec * 1000))
        remainingMs = next
        if (next > totalMs || !timerRunning) totalMs = Math.max(totalMs, next)
        timerFinished = false
    }

    function parseAndSet(raw) {
        const s = String(raw || "").trim().toLowerCase()
        if (!s) return false
        // Support "1h30m", "25m", "90s", or "HH:MM:SS" / "MM:SS" / plain minutes
        let sec = 0
        if (s.includes(":")) {
            const p = s.split(":").map(x => parseInt(x, 10))
            if (p.some(isNaN)) return false
            if (p.length === 2) sec = p[0] * 60 + p[1]
            else if (p.length === 3) sec = p[0] * 3600 + p[1] * 60 + p[2]
            else return false
        } else if (/[hms]/.test(s)) {
            const mh = s.match(/(\d+)\s*h/)
            const mm = s.match(/(\d+)\s*m/)
            const ms = s.match(/(\d+)\s*s/)
            if (mh) sec += parseInt(mh[1], 10) * 3600
            if (mm) sec += parseInt(mm[1], 10) * 60
            if (ms) sec += parseInt(ms[1], 10)
        } else {
            const n = parseFloat(s)
            if (isNaN(n) || n <= 0) return false
            sec = Math.round(n * 60)
        }
        if (sec <= 0) return false
        setDurationSeconds(sec)
        return true
    }

    function toggleTimer() {
        if (timerRunning) {
            timerRunning = false
        } else {
            if (remainingMs <= 0) remainingMs = totalMs
            timerFinished = false
            _lastTick = Date.now()
            timerRunning = true
        }
    }

    function resetTimer() {
        timerRunning = false
        timerFinished = false
        remainingMs = totalMs
    }

    function toggleStopwatch() {
        if (swRunning) {
            swRunning = false
        } else {
            _lastTick = Date.now()
            swRunning = true
        }
    }

    function recordLap() {
        if (swElapsedMs <= 0) return
        const split = swElapsedMs - lastLapMs
        lastLapMs = swElapsedMs
        const next = laps.slice()
        next.unshift({ num: next.length + 1, splitMs: split, totalMs: swElapsedMs })
        if (next.length > 30) next.length = 30
        laps = next
    }

    function resetStopwatch() {
        swRunning = false
        swElapsedMs = 0
        lastLapMs = 0
        laps = []
    }

    function playChime() {
        Quickshell.execDetached([
            "sh", "-c",
            "for f in /usr/share/sounds/freedesktop/stereo/complete.oga /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga /usr/share/sounds/freedesktop/stereo/bell.oga; do " +
            "  if [ -f \"$f\" ]; then " +
            "    if command -v pw-play >/dev/null 2>&1; then pw-play \"$f\" >/dev/null 2>&1 & exit 0; " +
            "    elif command -v paplay >/dev/null 2>&1; then paplay \"$f\" >/dev/null 2>&1 & exit 0; fi; " +
            "  fi; " +
            "done"
        ])
    }

    Timer {
        interval: 100
        repeat: true
        running: root.timerRunning || root.swRunning
        onTriggered: {
            const now = Date.now()
            const dt = Math.max(0, Math.min(2000, now - root._lastTick))
            root._lastTick = now

            if (root.timerRunning) {
                root.remainingMs = Math.max(0, root.remainingMs - dt)
                if (root.remainingMs <= 0) {
                    root.timerRunning = false
                    root.timerFinished = true
                    root.playChime()
                    const title = root.label.trim() !== "" ? ("Timer · " + root.label.trim()) : "Timer Complete"
                    const detail = "Finished " + root.formatCountdown(root.totalMs) + " countdown"
                    root.completed(title, detail)
                }
            }

            if (root.swRunning) {
                root.swElapsedMs += dt
            }
        }
    }
}
