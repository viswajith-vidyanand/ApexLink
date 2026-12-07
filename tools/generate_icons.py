from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

# Stitch v3 AMOLED Motorsport Brand Tokens (`windows_companion_receiver_amoled` & `android_connect_hub`)
BRAND_CRIMSON = (0xFF, 0x52, 0x5C, 0xFF)
BRAND_CRIMSON_EDGE = (0xE0, 0x3D, 0x48, 0xFF)
ON_PRIMARY = (0x2B, 0x00, 0x04, 0xFF)


def _cubic_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    steps: int = 24,
) -> list[tuple[float, float]]:
    pts: list[tuple[float, float]] = []
    for i in range(1, steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = (
            mt**3 * p0[0]
            + 3 * mt**2 * t * p1[0]
            + 3 * mt * t**2 * p2[0]
            + t**3 * p3[0]
        )
        y = (
            mt**3 * p0[1]
            + 3 * mt**2 * t * p1[1]
            + 3 * mt * t**2 * p2[1]
            + t**3 * p3[1]
        )
        pts.append((x, y))
    return pts


def _helmet_polygons_24() -> list[list[tuple[float, float]]]:
    """Exact Material `sports_motorsports` baseline polygons in 24x24 space."""
    # Visor cutout shape
    visor: list[tuple[float, float]] = [(12.0, 11.390625)]
    visor.extend(
        _cubic_bezier(
            visor[-1],
            (12.0, 10.734375),
            (11.625, 10.171875),
            (11.015625, 9.890625),
        )
    )
    visor.append((5.4375, 7.546875))
    visor.extend(
        _cubic_bezier(
            visor[-1],
            (3.9375, 9.234375),
            (3.140625, 11.25),
            (2.625, 12.984375),
        )
    )
    visor.append((10.40625, 12.984375))
    visor.extend(
        _cubic_bezier(
            visor[-1],
            (11.296875, 12.984375),
            (12.0, 12.28125),
            (12.0, 11.390625),
        )
    )

    # Outer racing helmet shell
    shell: list[tuple[float, float]] = [(21.9375, 11.203125)]
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (21.5625, 6.796875),
            (17.390625, 3.75),
            (12.984375, 4.03125),
        )
    )
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (10.453125, 4.171875),
            (8.53125, 4.96875),
            (7.03125, 6.046875),
        )
    )
    shell.append((11.8125, 8.0625))
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (13.125, 8.625),
            (13.96875, 9.9375),
            (13.96875, 11.390625),
        )
    )
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (13.96875, 13.359375),
            (12.375, 15.0),
            (10.359375, 15.0),
        )
    )
    shell.append((2.203125, 15.0))
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (2.015625, 16.3125),
            (2.015625, 17.203125),
            (2.015625, 17.203125),
        )
    )
    shell.append((2.015625, 18.0))
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (2.015625, 19.078125),
            (2.90625, 20.015625),
            (3.984375, 20.015625),
        )
    )
    shell.append((14.015625, 20.015625))
    shell.extend(
        _cubic_bezier(
            shell[-1],
            (18.65625, 20.015625),
            (22.40625, 15.984375),
            (21.9375, 11.203125),
        )
    )
    return [visor, shell]


def render_icon(size: int = 1024, rounded_badge: bool = True) -> Image.Image:
    # Render at 2x supersampling for razor-sharp antialiasing.
    work = size * 2
    canvas = Image.new("RGBA", (work, work), (0, 0, 0, 0) if rounded_badge else BRAND_CRIMSON)
    draw = ImageDraw.Draw(canvas)

    if rounded_badge:
        pad = int(work * 0.04)
        radius = int(work * 0.22)
        draw.rounded_rectangle(
            [pad, pad, work - pad, work - pad],
            radius=radius,
            fill=BRAND_CRIMSON,
            outline=BRAND_CRIMSON_EDGE,
            width=max(2, int(work * 0.014)),
        )
    else:
        draw.rectangle([0, 0, work, work], fill=BRAND_CRIMSON)

    icon_scale = (work * 0.60) / 24.0
    offset_x = (work - 24.0 * icon_scale) / 2.0
    offset_y = (work - 24.0 * icon_scale) / 2.0

    for poly in _helmet_polygons_24():
        scaled = [(offset_x + x * icon_scale, offset_y + y * icon_scale) for x, y in poly]
        draw.polygon(scaled, fill=ON_PRIMARY)

    return canvas.resize((size, size), Image.Resampling.LANCZOS)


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
    docs_preview_path = ROOT / "docs" / "images" / "app-icon-preview.png"
    master.resize((256, 256), Image.Resampling.LANCZOS).save(docs_preview_path, format="PNG")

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

    print(f"Generated {ico_path}, previews, and {len(android_sizes)} Android mipmap icons.")


if __name__ == "__main__":
    main()
