#!/usr/bin/env python3
"""OKLCH auto color matcher for quickshell-lite.

Samples a wallpaper image (or video frame via ffmpeg), finds the dominant accent
hue in perceptually-uniform OKLCH space, writes ~/.config/quickshell-lite/colors.json,
and applies matching window border colors live in Hyprland via hyprctl.

Usage:
    palette.py /path/to/wallpaper.{jpg,png,webp,mp4,webm,mkv,mov,gif}
"""
import json
import math
import pathlib
import subprocess
import sys

VIDEO_EXT = {".mp4", ".mkv", ".webm", ".mov", ".gif"}
CONFIG_DIR = pathlib.Path(__file__).resolve().parent.parent
COLORS_FILE = CONFIG_DIR / "colors.json"
CACHE_DIR = pathlib.Path.home() / ".cache" / "quickshell-lite"
WALL_FILE = CACHE_DIR / "wallpaper"


def _linear(v: float) -> float:
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def _gamma(v: float) -> float:
    return 12.92 * v if v <= 0.0031308 else 1.055 * (v ** (1 / 2.4)) - 0.055


LINEAR = [_linear(n / 255) for n in range(256)]


def rgb_to_oklch(r: int, g: int, b: int):
    rl, gl, bl = LINEAR[r], LINEAR[g], LINEAR[b]
    l = (0.4122214708 * rl + 0.5363325363 * gl + 0.0514459929 * bl) ** (1 / 3)
    m = (0.2119034982 * rl + 0.6806995451 * gl + 0.1073969566 * bl) ** (1 / 3)
    s = (0.0883024619 * rl + 0.2817188376 * gl + 0.6299787005 * bl) ** (1 / 3)
    a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    b_ = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, math.hypot(a, b_), math.degrees(math.atan2(b_, a)) % 360


def oklch_to_rgb(light: float, chroma: float, hue: float):
    a = chroma * math.cos(math.radians(hue))
    b = chroma * math.sin(math.radians(hue))
    l = (light + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (light - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (light - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return (
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    )


def hex_of(light: float, chroma: float, hue: float) -> str:
    light = max(0.0, min(1.0, light))
    if any(v < -1e-4 or v > 1.0001 for v in oklch_to_rgb(light, chroma, hue)):
        lo, hi = 0.0, chroma
        for _ in range(14):
            mid = (lo + hi) / 2
            if any(v < -1e-4 or v > 1.0001 for v in oklch_to_rgb(light, mid, hue)):
                hi = mid
            else:
                lo = mid
        chroma = lo
    rgb = oklch_to_rgb(light, chroma, hue)
    return "#" + "".join(f"{round(255 * _gamma(max(0.0, min(1.0, v)))):02x}" for v in rgb)


def hypr_rgb(hex_color: str) -> str:
    return f"rgb({hex_color.lstrip('#')})"


def apply_compositor_colors(palette: dict) -> None:
    """Apply matching border/ring colors for Hyprland (live), Niri (KDL), and MangoWC (conf)."""
    active = hypr_rgb(palette["accent"])
    inactive = hypr_rgb(palette["bg"])
    secondary = hypr_rgb(palette["muted"])
    error = hypr_rgb(palette["crit"])
    fg = hypr_rgb(palette["fg"])
    accent_fg = hypr_rgb(palette["accentText"])

    # Hyprland (live via hyprctl eval)
    if subprocess.run(["sh", "-c", "[ -n \"${HYPRLAND_INSTANCE_SIGNATURE:-}\" ]"]).returncode == 0:
        lua = (
            f'hl.config({{'
            f'general={{col={{active_border="{active}",inactive_border="{inactive}"}}}},'
            f'group={{col={{border_active="{secondary}",border_inactive="{inactive}",'
            f'border_locked_active="{error}",border_locked_inactive="{inactive}"}},'
            f'groupbar={{col={{active="{secondary}",inactive="{inactive}",'
            f'locked_active="{error}",locked_inactive="{inactive}"}},'
            f'text_color="{accent_fg}",text_color_inactive="{fg}"}}}}'
            f'}})'
        )
        subprocess.run(["hyprctl", "eval", lua], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # Niri color include file (~/.config/niri/quickshell-lite-colors.kdl)
    in_niri = bool(subprocess.run(["sh", "-c", "[ -n \"${NIRI_SOCKET:-}\" ]"]).returncode == 0)
    niri_dir = pathlib.Path.home() / ".config" / "niri"
    if in_niri:
        niri_dir.mkdir(parents=True, exist_ok=True)
    if niri_dir.is_dir():
        (niri_dir / "quickshell-lite-colors.kdl").write_text(
            f'layout {{\n'
            f'    focus-ring {{\n'
            f'        active-color "{palette["accent"]}"\n'
            f'        inactive-color "{palette["bg"]}"\n'
            f'    }}\n'
            f'    border {{\n'
            f'        active-color "{palette["accent"]}"\n'
            f'        inactive-color "{palette["bg"]}"\n'
            f'    }}\n'
            f'}}\n'
        )

    # MangoWC color include file (~/.config/mango/quickshell-lite-colors.conf) + live reload
    in_hypr = bool(subprocess.run(["sh", "-c", "[ -n \"${HYPRLAND_INSTANCE_SIGNATURE:-}\" ]"]).returncode == 0)
    in_mango = not in_hypr and not in_niri and bool(subprocess.run(["sh", "-c", "command -v mmsg >/dev/null 2>&1"]).returncode == 0)
    mango_dir = pathlib.Path.home() / ".config" / "mango"
    if in_mango:
        mango_dir.mkdir(parents=True, exist_ok=True)
    if mango_dir.is_dir():
        acc_hex = palette["accent"].lstrip("#")[-6:].lower()
        bg_hex = palette["bg"].lstrip("#")[-6:].lower()
        (mango_dir / "quickshell-lite-colors.conf").write_text(
            f"focus_color=0x{acc_hex}ff\n"
            f"border_color=0x{bg_hex}ff\n"
        )
        if in_mango:
            if subprocess.run(["mmsg", "-s", "-d", "reload_config"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode != 0:
                subprocess.run(["mmsg", "-d", "reload_config"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def sample_pixels(path: pathlib.Path):
    w, h = 96, 54
    is_video = path.suffix.lower() in VIDEO_EXT
    raw = b""
    for seek in (("0", "4", "9") if is_video else (None,)):
        cmd = ["ffmpeg", "-nostdin", "-loglevel", "error"]
        if seek:
            cmd += ["-ss", seek]
        cmd += ["-i", str(path), "-frames:v", "1", "-vf", f"scale={w}:{h}", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
        res = subprocess.run(cmd, capture_output=True, timeout=20)
        raw += res.stdout[: w * h * 3]
    if not raw:
        raise RuntimeError(f"Could not read image/video frames from {path}")
    return [tuple(raw[i : i + 3]) for i in range(0, len(raw) - 2, 3)]


def extract_palette(path: pathlib.Path) -> dict:
    pixels = [rgb_to_oklch(*p) for p in sample_pixels(path)]
    bins = [0.0] * 72
    for l, c, h in pixels:
        if c > 0.03 and 0.15 < l < 0.97:
            bins[int(h / 5) % 72] += c
    smooth = [sum(bins[(n + d) % 72] * w for d, w in ((-2, 1), (-1, 2), (0, 3), (1, 2), (2, 1))) for n in range(72)]
    best = max(range(72), key=lambda n: smooth[n])
    total = sum(smooth)

    if not total or smooth[best] < total * 0.004:
        accent_l, accent_c, accent_h = 0.70, 0.012, 250.0
    else:
        near = [
            (l, c)
            for l, c, h in pixels
            if c > 0.03 and 0.15 < l < 0.97 and min((h / 5 - best - 0.5) % 72, (best + 0.5 - h / 5) % 72) < 2.5
        ]
        near.sort(key=lambda e: -e[1])
        near = near[: max(1, len(near) // 3)]
        # Exact gentoolarp-shell OKLCH accent & glass lightness/chroma formula
        accent_l = max(0.58, min(0.76, sum(e[0] for e in near) / len(near)))
        accent_c = max(0.09, min(0.18, (sum(e[1] for e in near) / len(near)) * 1.2))
        accent_h = best * 5 + 2.5

    calm = min(1.0, accent_c / 0.09)
    warn_h = 88.0 if min((accent_h - 88) % 360, (88 - accent_h) % 360) > 25 else 65.0
    accent_hex = hex_of(accent_l, accent_c, accent_h)

    return {
        "bg": hex_of(0.34, 0.065 * calm, accent_h),
        "barGlass": accent_hex,
        "surface": hex_of(0.44, 0.09 * calm, accent_h),
        "fg": hex_of(0.97, 0.014 * calm, accent_h),
        "muted": hex_of(0.86, 0.05 * calm, accent_h),
        "accent": hex_of(max(accent_l, 0.72), max(accent_c, 0.12) * calm, accent_h),
        "accentText": hex_of(0.20, 0.03 * calm, accent_h),
        "good": hex_of(0.84, 0.10, 145.0),
        "warn": hex_of(0.86, 0.15, warn_h),
        "crit": hex_of(0.69, 0.18, 18.0),
        "barOpacity": 0.40,
        "panelOpacity": 0.52,
    }


def main():
    if len(sys.argv) < 2:
        print("Usage: palette.py /path/to/wallpaper", file=sys.stderr)
        sys.exit(1)
    path = pathlib.Path(sys.argv[1]).expanduser().resolve()
    if not path.is_file():
        print(f"File not found: {path}", file=sys.stderr)
        sys.exit(1)

    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    WALL_FILE.write_text(str(path) + "\n")

    palette = extract_palette(path)
    tmp = COLORS_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(palette, indent=2) + "\n")
    tmp.replace(COLORS_FILE)
    apply_compositor_colors(palette)
    print(json.dumps(palette))


if __name__ == "__main__":
    main()
