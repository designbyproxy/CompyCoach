#!/usr/bin/env python3
"""Regenerate the landing page's images in site/img/ from docs/screenshots/ and the app icon.

Run after scripts/make-screenshots.sh so the site shows the same screens as the README.
Needs Pillow with WebP support (Xcode's python3 has it): python3 scripts/make-site-images.py
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "docs" / "screenshots"
OUT = ROOT / "site" / "img"

# Full-screen takeovers: two widths for srcset.
TAKEOVERS = ["squats", "pushups", "situps", "stretch", "eyes", "walk"]
WIDTHS = [960, 1600]


def save_webp(image: Image.Image, path: Path, quality: int = 82) -> None:
    image.save(path, "WEBP", quality=quality, method=6)
    print(f"{path.relative_to(ROOT)}  {image.width}x{image.height}  {path.stat().st_size // 1024} KB")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)

    for name in TAKEOVERS:
        source = Image.open(SHOTS / f"{name}.png").convert("RGB")
        for width in WIDTHS:
            height = round(source.height * width / source.width)
            save_webp(source.resize((width, height), Image.LANCZOS), OUT / f"{name}-{width}.webp")

    # The menu and the Walk Hours window keep their transparent corners.
    for name in ["menu", "walkhours"]:
        window = Image.open(SHOTS / f"{name}.png").convert("RGBA")
        save_webp(window, OUT / f"{name}.webp", quality=88)

    # Social preview: the walk takeover cropped to 1200x630.
    walk = Image.open(SHOTS / "walk.png").convert("RGB")
    crop_h = round(walk.width * 630 / 1200)
    top = (walk.height - crop_h) // 2
    og = walk.crop((0, top, walk.width, top + crop_h)).resize((1200, 630), Image.LANCZOS)
    og.save(OUT / "og.png", optimize=True)
    print(f"site/img/og.png  1200x630")

    # Icons.
    icons = ROOT / "AppIcon.iconset"
    Image.open(icons / "icon_256x256.png").save(OUT / "icon-256.png", optimize=True)
    Image.open(icons / "icon_32x32@2x.png").save(OUT / "favicon-64.png", optimize=True)
    Image.open(icons / "icon_128x128@2x.png").resize((180, 180), Image.LANCZOS).save(
        OUT / "apple-touch-icon.png", optimize=True)
    print("site/img/icon-256.png, favicon-64.png, apple-touch-icon.png")


if __name__ == "__main__":
    main()
