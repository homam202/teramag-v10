#!/usr/bin/env python3
"""Generates the Android launcher icons (legacy + adaptive) and sets the app label.

Run from the Flutter app directory:   python3 tool/make_icons.py [path/to/icon.png]
 - With an image: that image is used (a square PNG of 512x512 or more works best).
 - Without: the built-in TerraMag icon (navy tile, cyan isometric grid + waves, gold target) is drawn.
"""
import math
import os
import re
import sys

from PIL import Image, ImageDraw

NAVY = (11, 19, 43)
DEEP = (7, 13, 31)
CYAN = (0, 229, 255)
GOLD = (255, 215, 0)

RES = 'android/app/src/main/res'
MANIFEST = 'android/app/src/main/AndroidManifest.xml'
DENSITIES = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}


def draw_art(img, scale, cy=0.0):
    """Draws the artwork on an RGBA canvas. Unit coordinates: centre = 0, size = 1."""
    S = img.size[0]
    d = ImageDraw.Draw(img)

    def px(u, v):
        return (S * (0.5 + u * scale), S * (0.5 + (v + cy) * scale))

    def line(points, width, color):
        w = max(1, int(S * width * scale))
        d.line([px(*p) for p in points], fill=color, width=w, joint='curve')
        r = w / 2
        for p in (points[0], points[-1]):
            x, y = px(*p)
            d.ellipse([x - r, y - r, x + r, y + r], fill=color)

    def iso(u, v):  # isometric grid point, u,v in 0..1
        return ((u - v) * 0.34, -0.02 + (u + v) * 0.17)

    # gold target cell (centre cell) with a soft glow
    cell = [iso(1 / 3, 1 / 3), iso(2 / 3, 1 / 3), iso(2 / 3, 2 / 3), iso(1 / 3, 2 / 3)]
    glow = Image.new('RGBA', img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.polygon([px(*p) for p in cell], fill=GOLD + (120,))
    from PIL import ImageFilter
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.035))
    img.alpha_composite(glow)
    d.polygon([px(*p) for p in cell], fill=GOLD)

    # cyan grid
    for i in range(4):
        t = i / 3
        line([iso(t, 0), iso(t, 1)], 0.022, CYAN + (235,))
        line([iso(0, t), iso(1, t)], 0.022, CYAN + (235,))

    # two magnetic waves above the grid
    for k, (alpha, width) in enumerate([(255, 0.040), (140, 0.030)]):
        pts = []
        for i in range(61):
            u = -0.40 + 0.80 * i / 60
            v = -0.30 + 0.085 * k + 0.060 * math.sin(i / 60 * 2 * math.pi * 1.5 + k * 1.2)
            pts.append((u, v))
        line(pts, width, CYAN + (alpha,))


def render_legacy(N, src=None):
    S = N * 4
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    if src is not None:
        img = src.resize((S, S), Image.LANCZOS).convert('RGBA')
    else:
        tile = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        td = ImageDraw.Draw(tile)
        r = int(S * 0.22)
        for y in range(S):  # subtle vertical gradient
            t = y / S
            c = tuple(int(DEEP[i] + (NAVY[i] - DEEP[i]) * (1 - t)) for i in range(3))
            td.line([(0, y), (S, y)], fill=c + (255,))
        mask = Image.new('L', (S, S), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=r, fill=255)
        img.paste(tile, (0, 0), mask)
        ImageDraw.Draw(img).rounded_rectangle([S * 0.012, S * 0.012, S * 0.988, S * 0.988], radius=r,
                                              outline=CYAN + (150,), width=max(2, int(S * 0.012)))
        draw_art(img, 0.80, cy=0.015)
    return img.resize((N, N), Image.LANCZOS)


def render_foreground(N, src=None):
    """Adaptive-icon foreground: 108dp canvas, artwork inside the central safe zone."""
    S = N * 4
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    if src is not None:
        inner = int(S * 0.57)  # keeps the logo inside circular launcher masks
        s2 = src.resize((inner, inner), Image.LANCZOS).convert('RGBA')
        img.paste(s2, ((S - inner) // 2, (S - inner) // 2), s2)
    else:
        draw_art(img, 0.56, cy=0.015)
    return img.resize((N, N), Image.LANCZOS)


def main():
    src = None
    if len(sys.argv) > 1 and os.path.isfile(sys.argv[1]):
        src = Image.open(sys.argv[1]).convert('RGBA')
        w, h = src.size
        m = min(w, h)  # centre-crop to a square
        src = src.crop(((w - m) // 2, (h - m) // 2, (w - m) // 2 + m, (h - m) // 2 + m))
        print('using custom icon', sys.argv[1], src.size)
    else:
        print('using the built-in TerraMag icon')

    bg = NAVY
    if src is not None:
        r, g, b, a = src.getpixel((2, 2))
        bg = (r, g, b)

    for name, mul in DENSITIES.items():
        d = os.path.join(RES, 'mipmap-' + name)
        os.makedirs(d, exist_ok=True)
        render_legacy(int(48 * mul), src).save(os.path.join(d, 'ic_launcher.png'))
        render_foreground(int(108 * mul), src).save(os.path.join(d, 'ic_launcher_foreground.png'))

    os.makedirs(os.path.join(RES, 'mipmap-anydpi-v26'), exist_ok=True)
    open(os.path.join(RES, 'mipmap-anydpi-v26', 'ic_launcher.xml'), 'w').write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/terramag_icon_bg"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '</adaptive-icon>\n')
    os.makedirs(os.path.join(RES, 'values'), exist_ok=True)
    open(os.path.join(RES, 'values', 'terramag_icon_colors.xml'), 'w').write(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="terramag_icon_bg">#%02X%02X%02X</color>\n</resources>\n' % bg)

    # launcher name: TerraMag
    if os.path.isfile(MANIFEST):
        s = open(MANIFEST, encoding='utf-8').read()
        s2 = re.sub(r'(<application[^>]*?android:label=")[^"]*(")', r'\1TerraMag\2', s, count=1)
        if s2 != s:
            open(MANIFEST, 'w', encoding='utf-8').write(s2)
            print('app label set to TerraMag')
    print('icons written')


if __name__ == '__main__':
    main()
