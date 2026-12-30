# john-shell

A lightweight, riced Wayland desktop shell built with [Quickshell](https://quickshell.outfoxxed.me/) for **Hyprland**, **Niri**, and **MangoWC**.

## Features

- **Adaptive Bar**: Resolution-based auto UI scaling, floating bar margins (top/bottom/sides) & corner radius, springy `OutBack` hover animations, and live transparent preview while dragging settings sliders.
- **Spring Morphing Panels**: Smooth spring physics morphing the bar into centered frosted-glass islands (Wi-Fi + Mullvad VPN shield, Calendar with notes & reminders, Volume slider, CPU Cat monitor, Media Player).
- **Riced Media Suite**:
  - Compact marquee bar scroller (left-click play/pause, right-click morphing pill).
  - Compact `600×84` glowing playhead media island + 60fps PipeWire `cava` mini-wave.
  - Right-click to expand into a full spinning-vinyl + animated tonearm + 3-mode 60fps `cava` visualizer deck with multi-player switching and inline `0–150%` volume boost.
- **Wayland Lockscreen**: On-demand `WlSessionLock` + PAM (`login`) lockscreen with blurred wallpaper backdrop, glowing clock, shake-on-error password pill, and automatic spinning-vinyl media deck when music is playing.
- **Video & Image Wallpapers + Live OKLCH Color Sync**: Uses tuned `mpvpaper` (with automatic `wallpaper.qml` fallback) and `ffmpeg` OKLCH palette extraction to theme the bar, panels, and compositor window borders/rings live.
- **Frosted Glass Settings & Setup Wizard**: Tabbed `FloatingWindow` Settings (Shell, Themes, Appearance, Windows, Display w/ Night Light & Display Scale slider, System), System Info window, and a two-stage Setup Wizard with automatic Laptop/Desktop resolution extrapolation.
- **Distro-Agnostic Dependency Detection**: Automatically probes installed binaries on startup and cleanly greys out optional features with `"Install <package> to use"` hints if a tool isn't installed.

## Base Dependencies

Only these are required for the base shell to run (all other features auto-detect their binaries via `Deps.qml` and grey out gracefully if not installed):

- **`quickshell`** — Wayland shell runtime
- **`qt6-declarative`** — QtQuick Effects & FileDialog (for blur/glow effects and wallpaper file picker)
- **`python3`** — system info, Niri IPC helper, and OKLCH palette script
- **A Nerd Font** (e.g. `ttf-jetbrains-mono-nerd`) — bar & UI icons

*(If you don't install `mpvpaper`, `qt6-multimedia` is used as a fallback for video wallpapers.)*

## Install

```bash
git clone https://github.com/fergusonpeter1234/john-shell.git ~/.config/quickshell-lite
cd ~/.config/quickshell-lite
./install.sh
```

## Updating

Your settings (`config.json`) and live wallpaper palette (`colors.json`) are ignored by git, so updates never overwrite or conflict with your personal config.

```bash
switch-shell update
```

Or manually:

```bash
cd ~/.config/quickshell-lite
git pull
./install.sh
```

*(If you cloned an older version before `config.json` / `colors.json` were untracked, run `cp config.json /tmp/ && cp colors.json /tmp/ && git checkout -- config.json colors.json && git pull && mv /tmp/config.json /tmp/colors.json . && ./install.sh` once.)*

### Optional Packages
- **Wallpaper backend** (auto-selected in order): `mpvpaper` (video + images, lowest RAM) → `awww` (images + GIFs) → `swaybg` (static images) → `qt6-multimedia` (`wallpaper.qml` fallback)
- `ffmpeg` — video thumbnails & OKLCH wallpaper color matching
- `cava` — 60fps audio visualizer
- `networkmanager` (`nmcli`) — Wi-Fi selector
- `mullvad-vpn` — Mullvad VPN shield indicator
- `hyprsunset` (Hyprland) / `wlsunset` or `gammastep` (Niri / MangoWC) — Night Light
- `fuzzel` — App menu launcher
- `wl-clipboard` — Copy Track / Copy System Details
- `wlr-randr` — live display scaling on MangoWC (`mmsg` is already bundled with `mangowm`)
