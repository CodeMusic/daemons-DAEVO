#!/usr/bin/env python3
"""Draws the app icon and Top Shelf images into Daevo/Assets.xcassets. Needs Pillow; run from the repo root.

The shapes are those of art/logo.svg (a 512 square); change both together.
"""
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

NIGHT, PANEL, INK, GOLD = "#181230", "#1f1840", "#ece6ff", "#f0c060"
EMERALD, PURPLE, RED = "#3fdc8f", "#9a5fd0", "#ce4646"
SS = 4  # drawn this many times larger, then reduced, for smooth edges
INFO = {"author": "xcode", "version": 1}
OUT = Path("Daevo/Assets.xcassets")
BRAND = OUT / "App Icon & Top Shelf Image.brandassets"


def logo(d, x, y, size):
    """The mark, in a square of `size` whose top-left is (x, y)."""
    k = size / 512

    def box(x0, y0, x1, y1, r, **kw):
        d.rounded_rectangle([x + x0 * k, y + y0 * k, x + x1 * k, y + y1 * k], radius=r * k, **kw)

    box(85, 45, 427, 243, 30, fill=GOLD)
    box(107, 67, 405, 221, 12, fill=PANEL)
    d.polygon([(x + px * k, y + py * k) for px, py in ((226, 108), (306, 144), (226, 180))], fill=GOLD)
    box(136, 286, 208, 372, 16, fill=EMERALD)
    box(220, 270, 292, 372, 16, fill=PURPLE)
    box(304, 286, 376, 372, 16, fill=RED)
    box(56, 300, 112, 456, 26, fill=INK)
    box(400, 300, 456, 456, 26, fill=INK)
    box(56, 372, 456, 456, 16, fill=INK)


def canvas(w, h, fill):
    return Image.new("RGBA", (w * SS, h * SS), fill)


def save(img, path, w, h, opaque=False):
    img = img.resize((w, h), Image.LANCZOS)
    if opaque:
        img = img.convert("RGB")
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def put(path, obj):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, indent=2) + "\n")


def layer(stack, name, draw, w, h, scales, opaque):
    folder = stack / f"{name}.imagestacklayer"
    put(folder / "Contents.json", {"info": INFO})
    images = []
    for s in scales:
        file = f"{name.lower()}{'' if s == 1 else f'@{s}x'}.png"
        save(draw(w * s, h * s), folder / "Content.imageset" / file, w * s, h * s, opaque)
        images.append({"filename": file, "idiom": "tv", "scale": f"{s}x"})
    put(folder / "Content.imageset" / "Contents.json", {"images": images, "info": INFO})


def icon_back(w, h):
    return canvas(w, h, NIGHT)


def icon_front(w, h):
    img = canvas(w, h, (0, 0, 0, 0))
    size = h * SS * 0.86
    logo(ImageDraw.Draw(img), (w * SS - size) / 2, (h * SS - size) / 2 - h * SS * 0.01, size)
    return img


def stack(name, w, h, scales):
    folder = BRAND / f"{name}.imagestack"
    put(folder / "Contents.json", {"info": INFO, "layers": [{"filename": "Front.imagestacklayer"}, {"filename": "Back.imagestacklayer"}]})
    layer(folder, "Front", icon_front, w, h, scales, opaque=False)
    layer(folder, "Back", icon_back, w, h, scales, opaque=True)


def shelf(w, h):
    img = canvas(w, h, NIGHT)
    d = ImageDraw.Draw(img)
    size = h * SS * 0.56
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", int(h * SS * 0.27), index=1)
    gap = size * 0.16
    a, b = d.textlength("Dae", font=font), d.textlength("Vo", font=font)
    x = (w * SS - (size + gap + a + b)) / 2
    y = (h * SS - size) / 2
    logo(d, x, y, size)
    ty = h * SS / 2
    d.text((x + size + gap, ty), "Dae", font=font, fill=INK, anchor="lm")
    d.text((x + size + gap + a, ty), "Vo", font=font, fill=GOLD, anchor="lm")
    return img


def imageset(name, w, h):
    folder = BRAND / f"{name}.imageset"
    images = []
    for s in (1, 2):
        file = f"{name.lower().replace(' ', '-')}{'' if s == 1 else '@2x'}.png"
        save(shelf(w * s, h * s), folder / file, w * s, h * s, opaque=True)
        images.append({"filename": file, "idiom": "tv", "scale": f"{s}x"})
    put(folder / "Contents.json", {"images": images, "info": INFO})


put(OUT / "Contents.json", {"info": INFO})
put(BRAND / "Contents.json", {"assets": [
    {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
    {"filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
    {"filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"},
    {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
], "info": INFO})
stack("App Icon", 400, 240, (1, 2))
stack("App Icon - App Store", 1280, 768, (1,))
imageset("Top Shelf Image", 1920, 720)
imageset("Top Shelf Image Wide", 2320, 720)
