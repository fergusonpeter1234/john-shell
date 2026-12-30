#!/usr/bin/env bash
set -euo pipefail

# install.sh — installer for quickshell-lite
# Usage: ./install.sh [--no-launch]

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="$HOME/.config/quickshell-lite"
BIN_DIR="$HOME/.local/bin"
SWITCH_BIN="$BIN_DIR/switch-shell"
HYPR_LUA="$HOME/.config/hypr/hyprland.lua"
LAUNCH=1

for arg in "$@"; do
    case "$arg" in
        --no-launch) LAUNCH=0 ;;
        -h|--help)
            echo "Usage: $0 [--no-launch]"
            exit 0
            ;;
    esac
done

echo "==> Checking base dependencies..."
MISSING_BASE=()
command -v qs >/dev/null 2>&1 || MISSING_BASE+=("quickshell")
command -v python3 >/dev/null 2>&1 || MISSING_BASE+=("python3")

if (( ${#MISSING_BASE[@]} > 0 )); then
    echo "Missing required base dependencies: ${MISSING_BASE[*]}" >&2
    echo "Please install them using your distro's package manager (plus qt6-declarative and a Nerd Font), then re-run." >&2
    exit 1
else
    echo "    Base dependencies found (quickshell, python3)."
fi

OPT_MISSING=()
if ! command -v mpvpaper >/dev/null 2>&1 && ! command -v awww >/dev/null 2>&1 && ! command -v swaybg >/dev/null 2>&1; then
    OPT_MISSING+=("mpvpaper/awww/swaybg (wallpaper)")
fi
command -v ffmpeg >/dev/null 2>&1 || OPT_MISSING+=("ffmpeg")
command -v nmcli >/dev/null 2>&1 || OPT_MISSING+=("networkmanager/nmcli")
command -v cava >/dev/null 2>&1 || OPT_MISSING+=("cava")
command -v fuzzel >/dev/null 2>&1 || OPT_MISSING+=("fuzzel")
command -v wl-copy >/dev/null 2>&1 || OPT_MISSING+=("wl-clipboard")
if (( ${#OPT_MISSING[@]} > 0 )); then
    echo "    Optional packages not installed (those features will grey out automatically): ${OPT_MISSING[*]}"
fi

if [[ "$REPO_DIR" != "$TARGET_DIR" ]]; then
    echo "==> Installing to $TARGET_DIR..."
    if [[ -d "$TARGET_DIR" ]]; then
        BACKUP="${TARGET_DIR}.bak.$(date +%Y%m%d%H%M%S)"
        echo "    Backing up existing $TARGET_DIR -> $BACKUP"
        mv "$TARGET_DIR" "$BACKUP"
    fi
    cp -a "$REPO_DIR" "$TARGET_DIR"
else
    echo "==> Already located at $TARGET_DIR."
fi

chmod +x "$TARGET_DIR/scripts/palette.py" "$TARGET_DIR/scripts/wallpaper-set.sh" "$TARGET_DIR/install.sh"

echo "==> Installing switch-shell helper to $SWITCH_BIN..."
mkdir -p "$BIN_DIR"
SWITCH_TMP="${SWITCH_BIN}.tmp.$$"
cat > "$SWITCH_TMP" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/shell-switcher"
STATE_FILE="$STATE_DIR/current"
QS_LITE="$HOME/.config/quickshell-lite/shell.qml"
QS_LITE_WALL="$HOME/.config/quickshell-lite/wallpaper.qml"
MALLOC_TUNE="MALLOC_CONF=${MALLOC_CONF:-narenas:2,background_thread:true,dirty_decay_ms:1000,muzzy_decay_ms:0}"
mkdir -p "$STATE_DIR"

current_shell() {
    if pgrep -f "qs.*quickshell-lite/[s]hell\.qml" >/dev/null 2>&1; then
        echo "lite"
    elif [[ -f "$STATE_FILE" ]]; then
        cat "$STATE_FILE"
    else
        echo "none"
    fi
}

stop_lite() {
    pkill -f "(qs|quickshell).*quickshell-lite/[s]hell\.qml" 2>/dev/null || true
    pkill -f "(qs|quickshell).*quickshell-lite/[w]allpaper\.qml" 2>/dev/null || true
    pkill -f "mpvpaper.*quickshell-lite-mpv\.sock" 2>/dev/null || true
    for _ in {1..20}; do
        if ! pgrep -f "(qs|quickshell).*quickshell-lite/[s]hell\.qml" >/dev/null 2>&1 \
           && ! pgrep -f "(qs|quickshell).*quickshell-lite/[w]allpaper\.qml" >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.1
    done
    pkill -9 -f "(qs|quickshell).*quickshell-lite/[s]hell\.qml" 2>/dev/null || true
    pkill -9 -f "(qs|quickshell).*quickshell-lite/[w]allpaper\.qml" 2>/dev/null || true
}

start_lite() {
    stop_lite
    echo "lite" > "$STATE_FILE"
    setsid -f env "$MALLOC_TUNE" qs -p "$QS_LITE" </dev/null >/tmp/quickshell-lite.log 2>&1
    "$HOME/.config/quickshell-lite/scripts/wallpaper-set.sh"
    echo "Started quickshell-lite (logs: /tmp/quickshell-lite.log)."
}

update_lite() {
    local dir="$HOME/.config/quickshell-lite"
    local bak_cfg="" bak_col=""
    [[ -f "$dir/config.json" ]] && bak_cfg="$(mktemp)" && cp -f "$dir/config.json" "$bak_cfg"
    [[ -f "$dir/colors.json" ]] && bak_col="$(mktemp)" && cp -f "$dir/colors.json" "$bak_col"
    git -C "$dir" checkout -- config.json colors.json 2>/dev/null || true
    git -C "$dir" pull --ff-only
    [[ -n "$bak_cfg" ]] && mv -f "$bak_cfg" "$dir/config.json"
    [[ -n "$bak_col" ]] && mv -f "$bak_col" "$dir/colors.json"
    "$dir/install.sh" --no-launch
    exec "$HOME/.local/bin/switch-shell" restart
}

case "${1:-start}" in
    status) echo "Active shell: $(current_shell)" ;;
    stop) stop_lite; echo "Stopped quickshell-lite." ;;
    start|lite|restart) start_lite ;;
    update) update_lite ;;
    *) echo "Usage: switch-shell [start|stop|restart|update|status]" >&2; exit 1 ;;
esac
EOF
chmod +x "$SWITCH_TMP"
mv -f "$SWITCH_TMP" "$SWITCH_BIN"

echo "==> Configuring compositor hooks (Hyprland / Niri / MangoWC)..."
if [[ -f "$HYPR_LUA" ]]; then
    if ! grep -q 'namespace = "quickshell-lite"' "$HYPR_LUA"; then
        cat >> "$HYPR_LUA" <<'EOF'

-- Frosted glass blur for quickshell-lite
hl.layer_rule({ match = { namespace = "quickshell-lite" }, blur = true, ignore_alpha = 0.1 })
hl.layer_rule({ match = { namespace = "quickshell-lite-setup" }, blur = true, ignore_alpha = 0.1 })
EOF
        echo "    Added blur layer rules to $HYPR_LUA."
    else
        echo "    Hyprland blur layer rules already present in $HYPR_LUA."
    fi
fi

NIRI_KDL="$HOME/.config/niri/config.kdl"
if [[ -f "$NIRI_KDL" ]]; then
    touch "$HOME/.config/niri/quickshell-lite-colors.kdl" "$HOME/.config/niri/quickshell-lite-settings.kdl"
    grep -q 'quickshell-lite-colors.kdl' "$NIRI_KDL" || printf '\ninclude "quickshell-lite-colors.kdl"\n' >> "$NIRI_KDL"
    grep -q 'quickshell-lite-settings.kdl' "$NIRI_KDL" || printf 'include "quickshell-lite-settings.kdl"\n' >> "$NIRI_KDL"
    echo "    Configured Niri includes in $NIRI_KDL."
fi

MANGO_CONF="$HOME/.config/mango/config.conf"
if [[ -f "$MANGO_CONF" ]]; then
    touch "$HOME/.config/mango/quickshell-lite-colors.conf" "$HOME/.config/mango/quickshell-lite-settings.conf"
    # Upgrade any old literal `~` source paths to expanded absolute paths
    sed -i "s|source=~/.config/mango/quickshell-lite-|source=$HOME/.config/mango/quickshell-lite-|g" "$MANGO_CONF"
    grep -q 'quickshell-lite-colors.conf' "$MANGO_CONF" || printf '\nsource=%s/.config/mango/quickshell-lite-colors.conf\n' "$HOME" >> "$MANGO_CONF"
    grep -q 'quickshell-lite-settings.conf' "$MANGO_CONF" || printf 'source=%s/.config/mango/quickshell-lite-settings.conf\n' "$HOME" >> "$MANGO_CONF"
    command -v mmsg >/dev/null 2>&1 && (mmsg -s -d reload_config >/dev/null 2>&1 || mmsg -d reload_config >/dev/null 2>&1 || true)
    echo "    Configured MangoWC sources in $MANGO_CONF."
fi

echo "==> Configuring terminal transparency for compositor blur..."
TERM_CONFIGURED=()

if command -v ghostty >/dev/null 2>&1 || [[ -d "$HOME/.config/ghostty" ]]; then
    mkdir -p "$HOME/.config/ghostty"
    cat > "$HOME/.config/ghostty/john-shell-blur.conf" <<'EOF'
# Auto-generated by john-shell for compositor blur
background-opacity = 0.80
EOF
    touch "$HOME/.config/ghostty/config"
    grep -q 'john-shell-blur.conf' "$HOME/.config/ghostty/config" || printf '\n# john-shell compositor blur\nconfig-file = john-shell-blur.conf\n' >> "$HOME/.config/ghostty/config"
    TERM_CONFIGURED+=("ghostty")
fi

if command -v foot >/dev/null 2>&1 || [[ -d "$HOME/.config/foot" ]]; then
    mkdir -p "$HOME/.config/foot"
    cat > "$HOME/.config/foot/john-shell-blur.ini" <<'EOF'
# Auto-generated by john-shell for compositor blur
[colors]
alpha=0.80
EOF
    touch "$HOME/.config/foot/foot.ini"
    grep -q 'john-shell-blur.ini' "$HOME/.config/foot/foot.ini" || printf '\n# john-shell compositor blur\ninclude=%s/.config/foot/john-shell-blur.ini\n' "$HOME" >> "$HOME/.config/foot/foot.ini"
    TERM_CONFIGURED+=("foot")
fi

if command -v kitty >/dev/null 2>&1 || [[ -d "$HOME/.config/kitty" ]]; then
    mkdir -p "$HOME/.config/kitty"
    cat > "$HOME/.config/kitty/john-shell-blur.conf" <<'EOF'
# Auto-generated by john-shell for compositor blur
background_opacity 0.80
EOF
    touch "$HOME/.config/kitty/kitty.conf"
    grep -q 'john-shell-blur.conf' "$HOME/.config/kitty/kitty.conf" || printf '\n# john-shell compositor blur\ninclude john-shell-blur.conf\n' >> "$HOME/.config/kitty/kitty.conf"
    TERM_CONFIGURED+=("kitty")
fi

if command -v alacritty >/dev/null 2>&1 || [[ -d "$HOME/.config/alacritty" ]]; then
    mkdir -p "$HOME/.config/alacritty"
    cat > "$HOME/.config/alacritty/john-shell-blur.toml" <<'EOF'
# Auto-generated by john-shell for compositor blur
[window]
opacity = 0.80
EOF
    touch "$HOME/.config/alacritty/alacritty.toml"
    if ! grep -q 'john-shell-blur.toml' "$HOME/.config/alacritty/alacritty.toml"; then
        if ! grep -q '^\s*import\s*=' "$HOME/.config/alacritty/alacritty.toml"; then
            printf '\n[general]\nimport = ["%s/.config/alacritty/john-shell-blur.toml"]\n' "$HOME" >> "$HOME/.config/alacritty/alacritty.toml"
        else
            echo "    Note: add \"$HOME/.config/alacritty/john-shell-blur.toml\" to your existing alacritty.toml import list."
        fi
    fi
    TERM_CONFIGURED+=("alacritty")
fi

if (( ${#TERM_CONFIGURED[@]} > 0 )); then
    echo "    Enabled blur transparency (0.80) for: ${TERM_CONFIGURED[*]} (reopen terminal to apply)."
fi

echo "==> Optional: JetBrainsMono Nerd Font recommended for icons."
echo "==> Done!"

if [[ "$LAUNCH" -eq 1 && -n "${WAYLAND_DISPLAY:-}" ]]; then
    echo "==> Launching quickshell-lite..."
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        hyprctl eval 'hl.layer_rule({ match = { namespace = "quickshell-lite" }, blur = true, ignore_alpha = 0.1 }); hl.layer_rule({ match = { namespace = "quickshell-lite-setup" }, blur = true, ignore_alpha = 0.1 })' >/dev/null 2>&1 || true
    fi
    "$SWITCH_BIN" start
fi

# Post-install notice for MangoWC optional helper package (mmsg is bundled with mangowm)
if command -v mango >/dev/null 2>&1 || [[ -d "$HOME/.config/mango" ]]; then
    if ! command -v wlr-randr >/dev/null 2>&1; then
        echo ""
        echo "==> MangoWC optional package not found: wlr-randr"
        echo "    Install wlr-randr with your distro's package manager for live screen detection and display scaling in Settings."
    fi
fi
