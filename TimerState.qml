import QtQuick
import Quickshell

// Multi-timer & Stopwatch background state.
// Supports multiple simultaneous labeled countdown timers + a Stopwatch with laps.
// Runs a single 100ms Timer ONLY while at least one timer or stopwatch is actively ticking.
Item {
    id: root

    property string mode: "timer"           // "timer" or "stopwatch"
    property int nextId: 2
    property var timers: [
        { id: 1, label: "Timer 1", totalMs: 5 * 60 * 1000, remainingMs: 5 * 60 * 1000, running: false, finished: false }
    ]
    property int selectedIndex: 0

    // Convenience accessors for the currently selected timer
    readonly property var current: (timers && timers.length > 0)
        ? timers[Math.max(0, Math.min(timers.length - 1, selectedIndex))]
        : ({ id: 0, label: "Timer 1", totalMs: 300000, remainingMs: 300000, running: false, finished: false })
    readonly property string label: current.label
    readonly property int totalMs: current.totalMs
    readonly property int remainingMs: current.remainingMs
    readonly property bool timerRunning: current.running
    readonly property bool timerFinished: current.finished
    readonly property real progress: totalMs > 0 ? Math.max(0, Math.min(1, remainingMs / totalMs)) : 0
    readonly property bool canResetTimer: timerRunning || timerFinished || remainingMs !== totalMs

    // Stopwatch state (milliseconds)
    property int swElapsedMs: 0
    property bool swRunning: false
    property var laps: []                   // [{ num, splitMs, totalMs }]
    property int lastLapMs: 0
    readonly property bool canResetStopwatch: swRunning || swElapsedMs > 0 || laps.length > 0

    property double _lastTick: 0

    readonly property int runningTimerCount: {
        let c = 0
        for (let i = 0; i < timers.length; i++) if (timers[i].running) c++
        return c
    }
    readonly property bool anyRunning: runningTimerCount > 0 || swRunning

    // Show the soonest-finishing running timer on the bar (plus +N if multiple are active)
    readonly property string barReadout: {
        let soonest = null
        for (let i = 0; i < timers.length; i++) {
            const t = timers[i]
            if (t.running && (!soonest || t.remainingMs < soonest.remainingMs)) soonest = t
        }
        if (soonest) {
            const extra = runningTimerCount > 1 ? (" +" + (runningTimerCount - 1)) : ""
            return formatCountdown(soonest.remainingMs) + extra
        }
        return swRunning ? formatStopwatch(swElapsedMs, false) : ""
    }

    signal completed(string title, string detail)

    function _updateAt(idx, patch) {
        if (idx < 0 || idx >= timers.length) return
        const next = timers.slice()
        next[idx] = Object.assign({}, next[idx], patch)
        timers = next
    }

    function selectTimer(idx) {
        if (idx >= 0 && idx < timers.length) selectedIndex = idx
    }

    function addTimer() {
        const num = nextId
        nextId += 1
        const next = timers.slice()
        next.push({
            id: num,
            label: "Timer " + num,
            totalMs: 5 * 60 * 1000,
            remainingMs: 5 * 60 * 1000,
            running: false,
            finished: false
        })
        timers = next
        selectedIndex = next.length - 1
    }

    function removeTimer(idx) {
        if (timers.length <= 1 || idx < 0 || idx >= timers.length) return
        const next = timers.slice()
        next.splice(idx, 1)
        timers = next
        if (selectedIndex >= next.length) selectedIndex = next.length - 1
    }

    function setLabel(text) {
        _updateAt(selectedIndex, { label: text })
    }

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
        _updateAt(selectedIndex, {
            running: false,
            finished: false,
            totalMs: s * 1000,
            remainingMs: s * 1000
        })
    }

    function adjustSeconds(deltaSec) {
        const cur = current
        const nextRem = Math.max(5000, Math.min(24 * 3600 * 1000, cur.remainingMs + deltaSec * 1000))
        const nextTot = (nextRem > cur.totalMs || !cur.running) ? Math.max(cur.totalMs, nextRem) : cur.totalMs
        _updateAt(selectedIndex, {
            remainingMs: nextRem,
            totalMs: nextTot,
            finished: false
        })
    }

    function parseAndSet(raw) {
        const s = String(raw || "").trim().toLowerCase()
        if (!s) return false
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
        const cur = current
        if (cur.running) {
            _updateAt(selectedIndex, { running: false })
        } else {
            if (!anyRunning) _lastTick = Date.now()
            _updateAt(selectedIndex, {
                remainingMs: cur.remainingMs <= 0 ? cur.totalMs : cur.remainingMs,
                finished: false,
                running: true
            })
        }
    }

    function resetTimer() {
        const cur = current
        _updateAt(selectedIndex, {
            running: false,
            finished: false,
            remainingMs: cur.totalMs
        })
    }

    function toggleStopwatch() {
        if (swRunning) {
            swRunning = false
        } else {
            if (!anyRunning) _lastTick = Date.now()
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
        running: root.anyRunning
        onTriggered: {
            const now = Date.now()
            const dt = Math.max(0, Math.min(2000, now - root._lastTick))
            root._lastTick = now

            let changed = false
            const doneList = []
            const next = root.timers.slice()
            for (let i = 0; i < next.length; i++) {
                const t = next[i]
                if (!t.running) continue
                const rem = Math.max(0, t.remainingMs - dt)
                if (rem <= 0) {
                    next[i] = Object.assign({}, t, { remainingMs: 0, running: false, finished: true })
                    doneList.push(next[i])
                } else {
                    next[i] = Object.assign({}, t, { remainingMs: rem })
                }
                changed = true
            }
            if (changed) root.timers = next

            if (doneList.length > 0) {
                root.playChime()
                for (let j = 0; j < doneList.length; j++) {
                    const d = doneList[j]
                    const name = (d.label && d.label.trim() !== "") ? d.label.trim() : "Timer"
                    root.completed("Timer · " + name, "Finished " + root.formatCountdown(d.totalMs) + " countdown")
                }
            }

            if (root.swRunning) {
                root.swElapsedMs += dt
            }
        }
    }
}
