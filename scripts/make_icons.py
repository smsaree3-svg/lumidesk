#!/usr/bin/env python3
"""Draw the LumiDesk icon set (Lumisha's sun mark) into branding/.

The mark is redrawn as vector shapes, so every size stays sharp:
one big centre disc and eight dots around it, in Lumisha red.
Usage: python3 scripts/make_icons.py [path/to/lumisha-wordmark.(png|webp)]
"""
import math, os, sys
from PIL import Image, ImageDraw

RED = (247, 24, 24, 255)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "branding")
os.makedirs(OUT, exist_ok=True)

# proportions measured from lumisha.in/icon-192.png (192 px canvas)
C_R, D_R, D_DIST = 40 / 192, 10 / 192, 67 / 192


def sun(size, pad=0.0, bg=None):
    s = size * 4  # supersample for smooth edges
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if bg:
        r = int(s * 0.18)
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=r, fill=bg)
    k = s * (1 - 2 * pad)
    cx = cy = s / 2
    cr, dr, dd = C_R * k, D_R * k, D_DIST * k
    # small sizes: make dots a bit bigger so they don't vanish
    if size <= 32:
        dr *= 1.35
    d.ellipse([cx - cr, cy - cr, cx + cr, cy + cr], fill=RED)
    for i in range(8):
        a = math.radians(-90 + 45 * i)
        x, y = cx + dd * math.cos(a), cy + dd * math.sin(a)
        d.ellipse([x - dr, y - dr, x + dr, y + dr], fill=RED)
    return im.resize((size, size), Image.LANCZOS)


def svg():
    cx = cy = 512
    k = 1024
    parts = [f'<circle cx="{cx}" cy="{cy}" r="{C_R*k:.1f}"/>']
    for i in range(8):
        a = math.radians(-90 + 45 * i)
        parts.append(
            f'<circle cx="{cx + D_DIST*k*math.cos(a):.1f}" cy="{cy + D_DIST*k*math.sin(a):.1f}" r="{D_R*k:.1f}"/>'
        )
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">'
            '<g fill="#F71818">' + "".join(parts) + "</g></svg>\n")


big = sun(1024, pad=0.02)
big.save(os.path.join(OUT, "icon.png"))
sun(1024, pad=0.10, bg=(255, 255, 255, 255)).save(os.path.join(OUT, "mac-icon.png"))
for n in (32, 64, 128):
    sun(n).save(os.path.join(OUT, f"{n}x{n}.png"))
sun(256).save(os.path.join(OUT, "128x128@2x.png"))
sun(48).save(os.path.join(OUT, "icon-48.png"))
ico_sizes = [256, 128, 96, 64, 48, 40, 32, 24, 20, 16]
sun(256).save(os.path.join(OUT, "icon.ico"), sizes=[(n, n) for n in ico_sizes],
              append_images=[sun(n) for n in ico_sizes])
sun(32).save(os.path.join(OUT, "tray-icon.ico"), sizes=[(32, 32)])
open(os.path.join(OUT, "icon.svg"), "w").write(svg())

# wordmark for the app's home page (max 300 x 60)
if len(sys.argv) > 1:
    wm = Image.open(sys.argv[1]).convert("RGBA")
    wm.thumbnail((300, 60), Image.LANCZOS)
    wm.save(os.path.join(OUT, "logo.png"))
print("icons written to", os.path.abspath(OUT))
