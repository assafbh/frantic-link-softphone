#!/usr/bin/env python3
"""Copy the frantic.link logo files into the Android resource directories.

Replace branding/frantic-logo-icon-full.png and branding/logo-bright-frantic.png,
then run this script from the repository root:

    python3 branding/sync_brand_assets.py
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BRAND = Path(__file__).resolve().parent
RES = ROOT / "app" / "src" / "main" / "res"
ICON = BRAND / "frantic-logo-icon-full.png"
WORDMARK = BRAND / "logo-bright-frantic.png"
HEADER = (0x47, 0x70, 0x4C, 255)


def fit(image: Image.Image, size: int, scale: float, background):
    canvas = Image.new("RGBA", (size, size), background)
    inner = max(1, int(size * scale))
    mark = image.convert("RGBA").resize((inner, inner), Image.Resampling.LANCZOS)
    offset = (size - inner) // 2
    canvas.alpha_composite(mark, (offset, offset))
    return canvas


def silhouette(image: Image.Image, size: int) -> Image.Image:
    source = image.convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    src = source.load()
    dst = out.load()
    for y in range(size):
        for x in range(size):
            red, green, blue, alpha = src[x, y]
            if alpha > 24 and green > red + 20 and green > blue + 20:
                dst[x, y] = (255, 255, 255, alpha)
    return out


def main():
    icon = Image.open(ICON)
    word = Image.open(WORDMARK).convert("RGBA")
    launcher_scales = {
        "mdpi": 48,
        "hdpi": 72,
        "xhdpi": 96,
        "xxhdpi": 144,
        "xxxhdpi": 192,
    }
    foreground_scales = {
        "mdpi": 108,
        "hdpi": 162,
        "xhdpi": 216,
        "xxhdpi": 324,
        "xxxhdpi": 432,
    }
    for bucket, size in launcher_scales.items():
        folder = RES / f"mipmap-{bucket}"
        folder.mkdir(parents=True, exist_ok=True)
        fitted = fit(icon, size, 0.72, HEADER)
        fitted.save(folder / "ic_launcher.png")
        fitted.save(folder / "ic_launcher_round.png")
    for bucket, size in foreground_scales.items():
        folder = RES / f"mipmap-{bucket}"
        folder.mkdir(parents=True, exist_ok=True)
        fit(icon, size, 0.62, (0, 0, 0, 0)).save(folder / "linphone_launcher_icon_foreground.png")

    nodpi = RES / "drawable-nodpi"
    nodpi.mkdir(parents=True, exist_ok=True)
    fit(icon, 432, 0.66, (0, 0, 0, 0)).save(nodpi / "frantic_splash_icon.png")
    icon.convert("RGBA").save(nodpi / "frantic_icon.png")
    word.save(nodpi / "frantic_wordmark.png")
    word.save(RES / "drawable" / "linphone_splashscreen_branding.png")
    silhouette(icon, 96).save(nodpi / "linphone_notification.png")
    xml_notification = RES / "drawable" / "linphone_notification.xml"
    if xml_notification.exists():
        xml_notification.unlink()
    print("Brand assets installed from", ICON.name, "and", WORDMARK.name)


if __name__ == "__main__":
    main()
