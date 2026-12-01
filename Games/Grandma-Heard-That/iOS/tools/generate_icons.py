#!/usr/bin/env python3
"""Generate every iOS / iPadOS app-icon size from the supplied Grandma artwork.

Rules (from the art direction brief):
  * preserve the supplied artwork's composition — no cropping, no edits;
  * no added text, logos or alternative artwork;
  * plain high-quality resampling only (Lanczos), RGB, no alpha
    (the App Store rejects icons with transparency).

Usage:
    python3 Games/Grandma-Heard-That/iOS/tools/generate_icons.py
    python3 Games/Grandma-Heard-That/iOS/tools/generate_icons.py --placeholder-if-missing

The artwork is NOT in the (public) repository until its usage rights are confirmed;
place it at Assets/Art/grandma_key_art_source.jpg locally. With
--placeholder-if-missing and no source, a plain placeholder (flat colour, no art, no
text) is written instead so CI can validate exports. Placeholder icons must never ship.

Reads  Assets/Art/grandma_key_art_source.jpg
Writes Game/assets/icons/ios/icon_<size>.png   (referenced by export_presets.cfg)
       Game/assets/icons/app_icon_256.png       (Godot project/editor icon)
       iOS/AppIcon.appiconset/                   (Xcode asset catalogue, for native use)
"""
import json
import pathlib
import sys

from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
GAME_ROOT = HERE.parent.parent
SOURCE = GAME_ROOT / "Assets" / "Art" / "grandma_key_art_source.jpg"
GODOT_OUT = GAME_ROOT / "Game" / "assets" / "icons" / "ios"
APPICONSET = GAME_ROOT / "iOS" / "AppIcon.appiconset"

# (pixel size, Godot 4.3 export preset key)
SIZES = [
    (1024, "icons/app_store_1024x1024"),
    (180, "icons/iphone_180x180"),
    (120, "icons/iphone_120x120"),
    (167, "icons/ipad_167x167"),
    (152, "icons/ipad_152x152"),
    (76, "icons/ipad_76x76"),
    (87, "icons/settings_87x87"),
    (58, "icons/settings_58x58"),
    (80, "icons/spotlight_80x80"),
    (40, "icons/spotlight_40x40"),
    (60, "icons/notification_60x60"),
]

# Xcode asset catalogue entries: (idiom, point size, scale, pixels)
CATALOGUE = [
    ("iphone", "20x20", "2x", 40), ("iphone", "20x20", "3x", 60),
    ("iphone", "29x29", "2x", 58), ("iphone", "29x29", "3x", 87),
    ("iphone", "40x40", "2x", 80), ("iphone", "40x40", "3x", 120),
    ("iphone", "60x60", "2x", 120), ("iphone", "60x60", "3x", 180),
    ("ipad", "20x20", "1x", 20), ("ipad", "20x20", "2x", 40),
    ("ipad", "29x29", "1x", 29), ("ipad", "29x29", "2x", 58),
    ("ipad", "40x40", "1x", 40), ("ipad", "40x40", "2x", 80),
    ("ipad", "76x76", "1x", 76), ("ipad", "76x76", "2x", 152),
    ("ipad", "83.5x83.5", "2x", 167),
    ("ios-marketing", "1024x1024", "1x", 1024),
]


def render(src: Image.Image, px: int) -> Image.Image:
    return src.resize((px, px), Image.LANCZOS)


def placeholder() -> Image.Image:
    """Flat midnight-purple square with a single yellow disc. Not the official icon."""
    from PIL import ImageDraw
    img = Image.new("RGB", (1024, 1024), (10, 4, 16))
    ImageDraw.Draw(img).ellipse((312, 312, 712, 712), fill=(255, 209, 77))
    return img


def main() -> int:
    if not SOURCE.exists():
        if "--placeholder-if-missing" in sys.argv:
            print("WARNING: artwork not present — writing PLACEHOLDER icons (validation only, never ship).")
            src = placeholder()
        else:
            print(f"Artwork not found at {SOURCE}. It is intentionally not committed (rights pending); "
                  "copy it there, or pass --placeholder-if-missing for validation builds.", file=sys.stderr)
            return 1
    else:
        src = Image.open(SOURCE).convert("RGB")
    if src.width != src.height:
        print(f"Source must be square, got {src.size}", file=sys.stderr)
        return 1
    if src.width < 1024:
        print(f"NOTE: source is {src.width}px; the 1024px App Store icon is upscaled. "
              "Supply a >=1024px master before release.")
    GODOT_OUT.mkdir(parents=True, exist_ok=True)
    APPICONSET.mkdir(parents=True, exist_ok=True)
    for px, _key in SIZES:
        render(src, px).save(GODOT_OUT / f"icon_{px}.png", optimize=True)
    render(src, 256).save(GAME_ROOT / "Game" / "assets" / "icons" / "app_icon_256.png", optimize=True)
    images = []
    for idiom, size, scale, px in CATALOGUE:
        name = f"icon_{px}.png"
        render(src, px).save(APPICONSET / name, optimize=True)
        images.append({"idiom": idiom, "size": size, "scale": scale, "filename": name})
    (APPICONSET / "Contents.json").write_text(json.dumps(
        {"images": images, "info": {"version": 1, "author": "Ridiculous Interactive"}}, indent=2) + "\n")
    print(f"Wrote {len(SIZES)} Godot icons to {GODOT_OUT.relative_to(GAME_ROOT)} "
          f"and {len(CATALOGUE)} catalogue entries to {APPICONSET.relative_to(GAME_ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
