#!/usr/bin/env bash
set -euo pipefail

# Lightweight wallpaper setter for quickshell-lite.
# Prefers mpvpaper (native C/libmpv, ~50-80 MB RAM, built-in auto-pause -p)
# and falls back to Qt wallpaper.qml if mpvpaper is not installed.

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

if command -v mpvpaper >/dev/null 2>&1; then
    # Try live IPC swap first (zero flicker, no restart)
    if [[ -S "$SOCK" ]] && pgrep -f "mpvpaper.*quickshell-lite-mpv.sock" >/dev/null 2>&1; then
        if python3 - "$SOCK" "$WALL" <<'PY' 2>/dev/null
import json, socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(1.5)
s.connect(sys.argv[1])
s.sendall((json.dumps({"command": ["loadfile", sys.argv[2], "replace"]}) + "\n").encode())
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
else
    if pgrep -f "qs.*quickshell-lite/[w]allpaper\.qml" >/dev/null 2>&1; then
        qs -p "$HOME/.config/quickshell-lite/wallpaper.qml" ipc call wallpaper open "$WALL" >/dev/null 2>&1 || true
    else
        setsid -f env MALLOC_CONF=narenas:2,background_thread:true,dirty_decay_ms:1000,muzzy_decay_ms:0 \
            qs -n -d -p "$HOME/.config/quickshell-lite/wallpaper.qml" </dev/null >/tmp/quickshell-lite-wall.log 2>&1
    fi
fi
