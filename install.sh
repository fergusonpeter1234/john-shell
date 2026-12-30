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

echo "==> Checking required packages..."
MISSING=()
command -v qs >/dev/null 2>&1 || MISSING+=("quickshell")
command -v ffmpeg >/dev/null 2>&1 || MISSING+=("ffmpeg")
command -v python3 >/dev/null 2>&1 || MISSING+=("python")
command -v nmcli >/dev/null 2>&1 || MISSING+=("networkmanager")
[[ -d /usr/lib/qt6/qml/QtMultimedia ]] || MISSING+=("qt6-multimedia")
[[ -d /usr/lib/qt6/qml/QtQuick/Dialogs ]] || MISSING+=("qt6-declarative")

if (( ${#MISSING[@]} > 0 )); then
    if command -v pacman >/dev/null 2>&1; then
        echo "Installing missing Arch packages: ${MISSING[*]}"
        sudo pacman -S --needed "${MISSING[@]}"
    else
        echo "Missing dependencies: ${MISSING[*]}" >&2
        echo "Install them with your distro's package manager and re-run." >&2
        exit 1
    fi
else
    echo "    All required dependencies found."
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

chmod +x "$TARGET_DIR/scripts/palette.py" "$TARGET_DIR/install.sh"

echo "==> Installing switch-shell helper to $SWITCH_BIN..."
mkdir -p "$BIN_DIR"
cat > "$SWITCH_BIN" <<'EOF'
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
    pkill -f "qs.*quickshell-lite/[s]hell\.qml" 2>/dev/null || true
    pkill -f "qs.*quickshell-lite/[w]allpaper\.qml" 2>/dev/null || true
}

start_lite() {
    stop_lite
    echo "lite" > "$STATE_FILE"
    setsid -f env "$MALLOC_TUNE" qs -p "$QS_LITE" </dev/null >/tmp/quickshell-lite.log 2>&1
    setsid -f env "$MALLOC_TUNE" qs -n -d -p "$QS_LITE_WALL" </dev/null >/tmp/quickshell-lite-wall.log 2>&1
    echo "Started quickshell-lite (logs: /tmp/quickshell-lite.log)."
}

case "${1:-start}" in
    status) echo "Active shell: $(current_shell)" ;;
    stop) stop_lite; echo "Stopped quickshell-lite." ;;
    start|lite|restart) start_lite ;;
    *) echo "Usage: switch-shell [start|stop|restart|status]" >&2; exit 1 ;;
esac
EOF
chmod +x "$SWITCH_BIN"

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
    grep -q 'quickshell-lite-colors.conf' "$MANGO_CONF" || printf '\nsource=~/.config/mango/quickshell-lite-colors.conf\n' >> "$MANGO_CONF"
    grep -q 'quickshell-lite-settings.conf' "$MANGO_CONF" || printf 'source=~/.config/mango/quickshell-lite-settings.conf\n' >> "$MANGO_CONF"
    echo "    Configured MangoWC sources in $MANGO_CONF."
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

# Post-install prompt for MangoWC optional helper packages
if command -v mango >/dev/null 2>&1 || [[ -d "$HOME/.config/mango" ]]; then
    MANGO_MISSING=()
    command -v mmsg >/dev/null 2>&1 || MANGO_MISSING+=("mmsg")
    command -v wlr-randr >/dev/null 2>&1 || MANGO_MISSING+=("wlr-randr")
    if (( ${#MANGO_MISSING[@]} > 0 )); then
        echo ""
        echo "==> MangoWC optional packages not yet installed: ${MANGO_MISSING[*]}"
        echo "    Benefits:"
        echo "      • mmsg      — live workspace badges, active app icons, and instant blur/color config reload"
        echo "      • wlr-randr — live screen detection and display scaling in Settings"
        read -rp "    Would you like to install ${MANGO_MISSING[*]} now? [Y/n] " MANGO_ANS || MANGO_ANS="n"
        if [[ -z "$MANGO_ANS" || "$MANGO_ANS" =~ ^[Yy]$ ]]; then
            for pkg in "${MANGO_MISSING[@]}"; do
                if [[ "$pkg" == "wlr-randr" ]]; then
                    if command -v pacman >/dev/null 2>&1; then
                        sudo pacman -S --needed wlr-randr || true
                    else
                        echo "    Please install wlr-randr with your distro's package manager."
                    fi
                elif [[ "$pkg" == "mmsg" ]]; then
                    if command -v yay >/dev/null 2>&1; then
                        yay -S --needed mangowc-git || true
                    elif command -v paru >/dev/null 2>&1; then
                        paru -S --needed mangowc-git || true
                    else
                        echo "    Install mmsg (bundled with MangoWC) from your AUR helper or MangoWC build."
                    fi
                fi
            done
        fi
    fi
fi
