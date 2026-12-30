#!/usr/bin/env bash
set -euo pipefail

# Lightweight multi-backend wallpaper setter for john-shell / quickshell-lite.
# Fallback order:
#   - Video (.mp4/.mkv/.webm/.mov): mpvpaper -> wallpaper.qml (qt6-multimedia)
#   - GIF (.gif):                   mpvpaper -> awww -> wallpaper.qml
#   - Image (.jpg/.png/.webp):      mpvpaper -> awww -> swaybg -> wallpaper.qml

CACHE_DIR="$HOME/.cache/quickshell-lite"
WALL_FILE="$CACHE_DIR/wallpaper"
SOCK="/tmp/quickshell-lite-mpv.sock"
mkdir -p "$CACHE_DIR"

WALL="${1:-}"
if [[ -z "$WALL" && -f "$WALL_FILE" ]]; then
    WALL="$(head -n 1 "$WALL_FILE" | tr -d '\r\n')"
fi

[[ -n "$WALL" && -f "$WALL" ]] || exit 0
printf '%s\n' "$WALL" > "$WALL_FILE"

LOWER="$(printf '%s' "$WALL" | tr '[:upper:]' '[:lower:]')"
IS_VIDEO=0
IS_GIF=0
case "$LOWER" in
    *.mp4|*.mkv|*.webm|*.mov) IS_VIDEO=1 ;;
    *.gif) IS_GIF=1 ;;
esac

has_qt_multimedia() {
    for d in /usr/lib/qt6/qml /usr/lib64/qt6/qml /usr/lib/*/qt6/qml; do
        [[ -d "$d/QtMultimedia" ]] && return 0
    done
    if command -v qmake6 >/dev/null 2>&1; then
        local qml_dir
        qml_dir="$(qmake6 -query QT_INSTALL_QML 2>/dev/null || true)"
        [[ -n "$qml_dir" && -d "$qml_dir/QtMultimedia" ]] && return 0
    fi
    return 1
}

stop_others() {
    local keep="$1"
    [[ "$keep" != "mpvpaper" ]] && pkill -f "mpvpaper.*quickshell-lite-mpv\.sock" 2>/dev/null || true
    [[ "$keep" != "swaybg" ]] && pkill -x swaybg 2>/dev/null || true
    [[ "$keep" != "qs" ]] && pkill -f "qs.*quickshell-lite/[w]allpaper\.qml" 2>/dev/null || true
}

# 1. mpvpaper (handles both video and images with low RAM & built-in auto-pause)
if command -v mpvpaper >/dev/null 2>&1; then
    stop_others mpvpaper
    if [[ -S "$SOCK" ]] && pgrep -f "mpvpaper.*quickshell-lite-mpv.sock" >/dev/null 2>&1; then
        if python3 - "$SOCK" "$WALL" <<'PY' 2>/dev/null
import json, socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(1.5)
s.connect(sys.argv[1])
s.sendall((json.dumps({"command": ["loadfile", sys.argv[2], "replace"]}) + "\n").encode())
s.sendall((json.dumps({"command": ["set_property", "pause", False]}) + "\n").encode())
s.close()
PY
        then
            exit 0
        fi
    fi

    pkill -f "mpvpaper.*quickshell-lite-mpv.sock" 2>/dev/null || true
    rm -f "$SOCK"
    setsid -f mpvpaper -p \
        -o "no-audio loop panscan=1.0 hwdec=auto-safe vd-lavc-threads=1 cache=no demuxer-readahead-secs=1 demuxer-max-bytes=4M demuxer-max-back-bytes=1M image-display-duration=inf input-ipc-server=$SOCK" \
        ALL "$WALL" </dev/null >/tmp/quickshell-lite-wall.log 2>&1
    exit 0
fi

# 2. awww / swww (images + animated GIFs)
if [[ "$IS_VIDEO" -eq 0 ]] && (command -v awww >/dev/null 2>&1 || command -v swww >/dev/null 2>&1); then
    stop_others awww
    AWWW_BIN="awww"
    AWWW_DAEMON="awww-daemon"
    if ! command -v awww >/dev/null 2>&1; then
        AWWW_BIN="swww"
        AWWW_DAEMON="swww-daemon"
    fi
    if ! pgrep -x "$AWWW_DAEMON" >/dev/null 2>&1; then
        setsid -f "$AWWW_DAEMON" </dev/null >/tmp/quickshell-lite-wall.log 2>&1
        sleep 0.3
    fi
    "$AWWW_BIN" img "$WALL" --transition-type fade --transition-duration 0.5 >/dev/null 2>&1 || true
    exit 0
fi

# 3. swaybg (static images)
if [[ "$IS_VIDEO" -eq 0 && "$IS_GIF" -eq 0 ]] && command -v swaybg >/dev/null 2>&1; then
    stop_others swaybg
    pkill -x swaybg 2>/dev/null || true
    setsid -f swaybg -i "$WALL" -m fill </dev/null >/tmp/quickshell-lite-wall.log 2>&1
    exit 0
fi

# 4. Qt Multimedia fallback (wallpaper.qml)
if has_qt_multimedia; then
    stop_others qs
    if pgrep -f "qs.*quickshell-lite/[w]allpaper\.qml" >/dev/null 2>&1; then
        qs -p "$HOME/.config/quickshell-lite/wallpaper.qml" ipc call wallpaper open "$WALL" >/dev/null 2>&1 || true
    else
        setsid -f env MALLOC_CONF=narenas:2,background_thread:true,dirty_decay_ms:1000,muzzy_decay_ms:0 \
            qs -n -d -p "$HOME/.config/quickshell-lite/wallpaper.qml" </dev/null >/tmp/quickshell-lite-wall.log 2>&1
    fi
    exit 0
fi

echo "No wallpaper backend found. Install mpvpaper, awww, swaybg, or qt6-multimedia." >&2
exit 1
