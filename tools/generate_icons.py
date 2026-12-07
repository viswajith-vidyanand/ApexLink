from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

CARBON = (0x11, 0x13, 0x18, 0xFF)
GUNMETAL = (0x2B, 0x30, 0x3C, 0xFF)
RACING_BLUE = (0x2E, 0x7C, 0xF6, 0xFF)
RACING_BLUE_BAND = (0x17, 0x33, 0x62, 0xFF)
PIT_WHITE = (0xF5, 0xF7, 0xFA, 0xFF)
FIA_CRIMSON = (0xE1, 0x06, 0x00, 0xFF)


def render_icon(size: int = 1024, rounded_badge: bool = True) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0) if rounded_badge else CARBON)
    draw = ImageDraw.Draw(canvas)

    pad = int(size * 0.04)
    radius = int(size * 0.22)
    if rounded_badge:
        draw.rounded_rectangle(
            [pad, pad, size - pad, size - pad],
            radius=radius,
            fill=CARBON,
            outline=GUNMETAL,
            width=max(2, int(size * 0.022)),
        )
    else:
        draw.rectangle([0, 0, size, size], fill=CARBON)

    # Subtle motorsport cobalt telemetry stripe behind the wheel
    band_top = int(size * 0.455)
    band_bottom = int(size * 0.545)
    inner_margin = int(size * 0.13)
    draw.rounded_rectangle(
        [inner_margin, band_top, size - inner_margin, band_bottom],
        radius=max(4, (band_bottom - band_top) // 2),
        fill=RACING_BLUE_BAND,
    )

    cx = cy = size / 2.0
    rim_r = size * 0.305
    rim_thick = max(4, int(size * 0.068))
    bbox = [cx - rim_r, cy - rim_r, cx + rim_r, cy + rim_r]

    # Crisp white motorsport steering wheel rim
    draw.arc(bbox, start=0, end=360, fill=PIT_WHITE, width=rim_thick)

    # Three spokes (left, right, bottom)
    spoke_half = size * 0.030
    hub_r = size * 0.105
    draw.rectangle(
        [cx - rim_r + rim_thick * 0.35, cy - spoke_half, cx - hub_r * 0.65, cy + spoke_half],
        fill=PIT_WHITE,
    )
    draw.rectangle(
        [cx + hub_r * 0.65, cy - spoke_half, cx + rim_r - rim_thick * 0.35, cy + spoke_half],
        fill=PIT_WHITE,
    )
    draw.rectangle(
        [cx - spoke_half, cy + hub_r * 0.65, cx + spoke_half, cy + rim_r - rim_thick * 0.35],
        fill=PIT_WHITE,
    )

    # 12-o'clock FIA Crimson racing center marker
    stripe_w = size * 0.030
    draw.rounded_rectangle(
        [
            cx - stripe_w,
            cy - rim_r - rim_thick * 0.05,
            cx + stripe_w,
            cy - rim_r + rim_thick * 1.02,
        ],
        radius=max(2, int(size * 0.012)),
        fill=FIA_CRIMSON,
    )

    # Cobalt center hub
    hub_halo_r = size * 0.125
    draw.ellipse(
        [cx - hub_halo_r, cy - hub_halo_r, cx + hub_halo_r, cy + hub_halo_r],
        fill=CARBON,
    )
    draw.ellipse(
        [cx - hub_r, cy - hub_r, cx + hub_r, cy + hub_r],
        fill=RACING_BLUE,
        outline=PIT_WHITE,
        width=max(2, int(size * 0.016)),
    )

    return canvas


def main() -> None:
    master = render_icon(1024, rounded_badge=True)

    desktop_assets = ROOT / "bridge" / "src" / "SimRacingController.Bridge.Desktop" / "Assets"
    desktop_assets.mkdir(parents=True, exist_ok=True)
    ico_path = desktop_assets / "app.ico"
    master.save(
        ico_path,
        format="ICO",
        sizes=[(256, 256), (128, 128), (64, 64), (48, 48), (32, 32), (24, 24), (16, 16)],
    )
    preview_path = ROOT / ".impeccable" / "review" / "app-icon-preview.png"
    preview_path.parent.mkdir(parents=True, exist_ok=True)
    master.resize((256, 256), Image.Resampling.LANCZOS).save(preview_path, format="PNG")

    res_dir = ROOT / "mobile" / "android" / "app" / "src" / "main" / "res"
    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in android_sizes.items():
        target = res_dir / folder / "ic_launcher.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        master.resize((px, px), Image.Resampling.LANCZOS).save(target, format="PNG")

    print(f"Generated {ico_path} and {len(android_sizes)} Android mipmap icons.")


if __name__ == "__main__":
    main()
