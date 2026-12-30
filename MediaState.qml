import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Pure MPRIS media state with automatic local caching of remote (http/https) album art
// so thumbnails and covers load reliably in both MediaScroller and MediaPanel.
Scope {
    id: root

    readonly property var playingPlayer: Mpris.players.values.find(p => p.isPlaying) ?? null
    property var lastPlayer: null
    property var forcedPlayer: null
    onPlayingPlayerChanged: if (playingPlayer) { lastPlayer = playingPlayer; if (!Mpris.players.values.includes(forcedPlayer)) forcedPlayer = null }

    readonly property var player: (forcedPlayer && Mpris.players.values.includes(forcedPlayer))
        ? forcedPlayer
        : playingPlayer
          ?? (Mpris.players.values.includes(lastPlayer) ? lastPlayer : null)
          ?? Mpris.players.values.find(p => p.trackArtUrl && p.trackArtUrl !== "")
          ?? Mpris.players.values[0]
          ?? null

    function selectPlayer(p) {
        forcedPlayer = p
        lastPlayer = p
    }

    readonly property bool active: player !== null && title !== ""
    readonly property bool playing: player?.isPlaying ?? false
    readonly property string title: (player?.trackTitle || player?.identity || "").replace(/[\r\n]+/g, " ")
    readonly property string artist: (player?.trackArtist ?? "").replace(/[\r\n]+/g, " ")

    readonly property string rawArtUrl: player?.trackArtUrl ?? ""
    property string cachedArtPath: ""
    property string fetchedForUrl: ""

    readonly property string art: {
        const u = rawArtUrl
        if (!u) return ""
        if (u.startsWith("/")) return "file://" + u
        if (u.startsWith("file://") || u.startsWith("data:")) return u
        if (/^https?:\/\//i.test(u)) {
            return (fetchedForUrl === u && cachedArtPath !== "") ? ("file://" + cachedArtPath) : ""
        }
        return ""
    }

    onRawArtUrlChanged: fetchArtIfNeeded()
    Component.onCompleted: fetchArtIfNeeded()

    function fetchArtIfNeeded() {
        const u = rawArtUrl
        if (!/^https?:\/\//i.test(u)) {
            fetchedForUrl = ""
            cachedArtPath = ""
            return
        }
        if (fetchedForUrl === u && cachedArtPath !== "") return
        artProc.pendingUrl = u
        artProc.command = [
            "sh", "-c",
            "DIR=/tmp/quickshell-lite-art; mkdir -p \"$DIR\"; " +
            "h=$(printf '%s' \"$1\" | sha1sum | cut -c1-16); " +
            "out=\"$DIR/$h.img\"; " +
            "if [ ! -s \"$out\" ]; then curl -fsSL --max-time 8 -o \"$out.tmp\" \"$1\" && mv -f \"$out.tmp\" \"$out\" || exit 1; fi; " +
            "printf '%s\\n' \"$out\"",
            "art", u
        ]
        artProc.running = true
    }

    Process {
        id: artProc
        property string pendingUrl: ""
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => artProc.buf += d }
        onStarted: buf = ""
        onExited: code => {
            if (code === 0 && artProc.pendingUrl === root.rawArtUrl) {
                root.fetchedForUrl = artProc.pendingUrl
                root.cachedArtPath = buf.trim()
            }
        }
    }

    readonly property real length: (player && player.lengthSupported && player.length > 0 && player.length < 1e7) ? player.length : 0
    property int posTick: 0
    readonly property real position: {
        void posTick
        return (player && player.positionSupported) ? Math.max(0, Math.min(length > 0 ? length : 1e9, player.position)) : 0
    }
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, position / length)) : 0
    readonly property bool canSeek: length > 0 && (player?.canSeek ?? false)
    property bool stopping: false

    Timer {
        interval: 1000
        repeat: true
        running: root.playing && root.length > 0
        onTriggered: {
            if (root.player && root.player.positionSupported) root.player.positionChanged()
            root.posTick++
        }
    }

    function clock(sec) {
        const s = Math.max(0, Math.floor(sec || 0))
        const h = Math.floor(s / 3600)
        const m = Math.floor((s % 3600) / 60)
        const r = s % 60
        const pad = n => n < 10 ? "0" + n : String(n)
        return h > 0 ? (h + ":" + pad(m) + ":" + pad(r)) : (m + ":" + pad(r))
    }
    function refresh() {
        if (player && player.positionSupported) player.positionChanged()
        posTick++
    }
    // fraction is 0..1 (matches gentoolarp-shell's MediaPanel scrub)
    function seekTo(fraction) {
        if (canSeek && player) {
            player.position = Math.max(0, Math.min(1, fraction)) * length
            posTick++
        }
    }
    function seekBy(delta) {
        if (canSeek && player) {
            player.position = Math.max(0, Math.min(length, position + delta))
            posTick++
        }
    }
    function toggle() { if (player?.canTogglePlaying) player.togglePlaying() }
    function next() { if (player?.canGoNext) player.next() }
    function prev() { if (player?.canGoPrevious) player.previous() }
}
