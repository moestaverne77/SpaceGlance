#!/usr/bin/env python3
"""Erzeugt das App-Icon (eigene Kachelgrafik). Benötigt Pillow."""
from pathlib import Path
from PIL import Image, ImageDraw

here = Path(__file__).resolve().parent
S = 4096  # vierfach zeichnen, dann verkleinern (Kantenglättung)

img = Image.new("RGBA", (S, S))
draw = ImageDraw.Draw(img)
draw.rounded_rectangle([400, 400, S - 400, S - 400], radius=740, fill=(30, 34, 52, 255))

# x, y, Breite, Höhe im Raster 0..100
tiles = [
    (0, 0, 56, 62, (64, 132, 246)),
    (0, 62, 32, 38, (52, 190, 130)),
    (32, 62, 24, 38, (145, 98, 230)),
    (56, 0, 44, 40, (250, 150, 50)),
    (56, 40, 26, 60, (236, 88, 140)),
    (82, 40, 18, 34, (245, 200, 60)),
    (82, 74, 18, 26, (60, 180, 200)),
]
origin, span, gap = 720, S - 1440, 30
for x, y, w, h, color in tiles:
    box = [origin + x / 100 * span + gap, origin + y / 100 * span + gap,
           origin + (x + w) / 100 * span - gap, origin + (y + h) / 100 * span - gap]
    draw.rounded_rectangle(box, radius=110, fill=color + (255,))

master = img.resize((1024, 1024), Image.LANCZOS)
master.save(here / "icon_1024.png")
iconset = here / "Icon.iconset"
iconset.mkdir(exist_ok=True)
for size in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        suffix = "@2x" if scale == 2 else ""
        master.resize((size * scale,) * 2, Image.LANCZOS).save(iconset / f"icon_{size}x{size}{suffix}.png")
