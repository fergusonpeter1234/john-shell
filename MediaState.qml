import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Pure MPRIS media state (no mpd/mpc dependency or polling).
Scope {
    id: root

    readonly property var playingPlayer: Mpris.players.values.find(p => p.isPlaying) ?? null
    property var lastPlayer: null
    onPlayingPlayerChanged: if (playingPlayer) lastPlayer = playingPlayer

    readonly property var player: playingPlayer
        ?? (Mpris.players.values.includes(lastPlayer) ? lastPlayer : Mpris.players.values[0])
        ?? null

    readonly property bool active: player !== null && title !== ""
    readonly property bool playing: player?.isPlaying ?? false
    readonly property string title: (player?.trackTitle || player?.identity || "").replace(/[\r\n]+/g, " ")
    readonly property string artist: (player?.trackArtist ?? "").replace(/[\r\n]+/g, " ")
    readonly property string art: {
        const u = player?.trackArtUrl ?? ""
        if (u.startsWith("/")) return "file://" + u
        return /^(file|https?|data):/i.test(u) ? u : ""
    }

    readonly property real length: (player && player.lengthSupported && player.length > 0 && player.length < 1e7) ? player.length : 0
    readonly property real position: (player && player.positionSupported) ? Math.max(0, Math.min(length > 0 ? length : 1e9, player.position)) : 0
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, position / length)) : 0

    function toggle() { if (player?.canTogglePlaying) player.togglePlaying() }
    function next() { if (player?.canGoNext) player.next() }
    function prev() { if (player?.canGoPrevious) player.previous() }
}
