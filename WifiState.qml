import QtQuick
import Quickshell
import Quickshell.Io

// Lightweight NetworkManager (nmcli) state for Wi-Fi icon and selector panel.
Scope {
    id: root

    property bool enabled: false
    property bool connected: false
    property string ssid: ""
    property int signal: 0
    property var networks: []
    property bool scanning: false
    property string connectingSsid: ""
    property string errorText: ""
    property bool vpnConnected: false
    property string vpnRelay: ""

    readonly property string icon: !enabled ? "\uF127" : "\uF1EB"

    function reset() {
        errorText = ""
        refresh(true)
    }

    function refresh(rescan) {
        if (scanning) return
        scanning = true
        const flag = rescan ? "--rescan yes " : ""
        listProc.command = ["sh", "-c",
            "nmcli -t -f WIFI general status; echo '---'; nmcli -t -f ACTIVE,SIGNAL,SECURITY,SSID dev wifi list " + flag + "2>/dev/null || nmcli -t -f ACTIVE,SIGNAL,SECURITY,SSID dev wifi list 2>/dev/null"]
        listProc.running = true
    }

    function toggleRadio() {
        errorText = ""
        actionProc.command = ["nmcli", "radio", "wifi", enabled ? "off" : "on"]
        actionProc.running = true
    }

    function connectTo(targetSsid, password) {
        if (!targetSsid) return
        errorText = ""
        connectingSsid = targetSsid
        actionProc.command = (password && password.length > 0)
            ? ["nmcli", "dev", "wifi", "connect", targetSsid, "password", password]
            : ["nmcli", "dev", "wifi", "connect", targetSsid]
        actionProc.running = true
    }

    function disconnect() {
        errorText = ""
        connectingSsid = ""
        actionProc.command = ["sh", "-c", "dev=$(nmcli -t -f DEVICE,TYPE,STATE dev | awk -F: '$2==\"wifi\" && $3==\"connected\"{print $1; exit}'); [ -n \"$dev\" ] && nmcli dev disconnect \"$dev\""]
        actionProc.running = true
    }

    Process {
        id: listProc
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => listProc.buf += d }
        onStarted: buf = ""
        onExited: code => {
            root.scanning = false
            const parts = buf.split("---\n")
            root.enabled = (parts[0] ?? "").trim().toLowerCase() === "enabled"
            const bySsid = {}
            let activeFound = false
            for (const raw of (parts[1] ?? "").split("\n")) {
                const line = raw.trim()
                if (!line) continue
                const i1 = line.indexOf(":")
                const i2 = i1 >= 0 ? line.indexOf(":", i1 + 1) : -1
                const i3 = i2 >= 0 ? line.indexOf(":", i2 + 1) : -1
                if (i1 < 0 || i2 < 0 || i3 < 0) continue
                const active = line.slice(0, i1) === "yes"
                const sig = parseInt(line.slice(i1 + 1, i2)) || 0
                const sec = line.slice(i2 + 1, i3).trim()
                const name = line.slice(i3 + 1).replace(/\\:/g, ":").trim()
                if (!name) continue
                const prev = bySsid[name]
                if (!prev || active || (!prev.active && sig > prev.signal)) {
                    bySsid[name] = { ssid: name, signal: sig, secure: sec !== "" && sec !== "--", active: active }
                }
                if (active) { activeFound = true; root.ssid = name; root.signal = sig }
            }
            root.connected = root.enabled && activeFound
            if (!root.connected) { root.ssid = ""; root.signal = 0 }
            const arr = Object.values(bySsid)
            arr.sort((a, b) => a.active !== b.active ? (a.active ? -1 : 1) : b.signal - a.signal)
            root.networks = arr
        }
    }

    Process {
        id: actionProc
        property string errBuf: ""
        stderr: SplitParser { splitMarker: ""; onRead: d => actionProc.errBuf += d }
        onStarted: errBuf = ""
        onExited: code => {
            root.connectingSsid = ""
            root.errorText = code !== 0 ? (errBuf.trim().split("\n")[0] || "Connection failed") : ""
            delayRefresh.restart()
        }
    }

    Process {
        id: vpnProc
        command: ["mullvad", "status"]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => vpnProc.buf += d }
        onStarted: buf = ""
        onExited: code => {
            const lines = buf.trim().split("\n")
            const first = (lines[0] ?? "").trim()
            root.vpnConnected = code === 0 && first.startsWith("Connected")
            let relay = ""
            for (const l of lines) {
                const m = l.match(/Relay:\s*(.+)/)
                if (m) { relay = m[1].trim(); break }
            }
            root.vpnRelay = root.vpnConnected ? relay : ""
        }
    }

    Timer { id: delayRefresh; interval: 600; onTriggered: root.refresh(false) }
    Timer {
        interval: 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: {
            if (!root.scanning && !actionProc.running) root.refresh(false)
            if (!vpnProc.running) vpnProc.running = true
        }
    }
}
