"""Generate Etiquette's flat icon textures.

Every icon is a white glyph on a transparent background, so the addon can tint
it with SetVertexColor. Shapes are described as simple geometry, rendered with
4x4 supersampling and written as 32-bit uncompressed TGA (the format WoW reads).

Usage:
    python tools/make_icons.py [--preview path/to/sheet.png]

Pure standard library; no Pillow required.
"""

import math
import os
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "media")
SS = 4  # supersampling factor per axis


# --------------------------------------------------------------------------
# Shape helpers. All coordinates are normalised: x right, y down, 0..1.
# --------------------------------------------------------------------------

def ellipse(cx, cy, rx, ry):
    return lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def rect(x0, y0, x1, y1):
    return lambda x, y: x0 <= x <= x1 and y0 <= y <= y1


def union(*shapes):
    return lambda x, y: any(s(x, y) for s in shapes)


def face(origin, u, v, lo=0.0, hi=1.0):
    """Parallelogram origin + a*u + b*v. Returns (inside, to_face_coords)."""
    ox, oy = origin
    det = u[0] * v[1] - u[1] * v[0]

    def coords(x, y):
        px, py = x - ox, y - oy
        a = (px * v[1] - py * v[0]) / det
        b = (u[0] * py - u[1] * px) / det
        return a, b

    def inside(x, y):
        a, b = coords(x, y)
        return lo <= a <= hi and lo <= b <= hi

    return inside, coords


def render(layers, size):
    """layers: list of (shape, alpha) painted in order (later overwrites)."""
    px = bytearray(size * size * 4)
    for j in range(size):
        for i in range(size):
            total = 0.0
            for sj in range(SS):
                for si in range(SS):
                    x = (i + (si + 0.5) / SS) / size
                    y = (j + (sj + 0.5) / SS) / size
                    a = 0.0
                    for shape, alpha in layers:
                        if shape(x, y):
                            a = alpha
                    total += a
            o = (j * size + i) * 4
            px[o:o + 4] = bytes((255, 255, 255, round(255 * total / (SS * SS))))
    return px


# --------------------------------------------------------------------------
# Icons
# --------------------------------------------------------------------------

def icon_circle():
    return [(circle(0.5, 0.5, 0.5), 1.0)]


def icon_dice():
    s, cx, cy = 0.40, 0.5, 0.52
    c = (cx, cy)
    ur = (0.866 * s, -0.5 * s)
    ul = (-0.866 * s, -0.5 * s)
    dn = (0.0, s)
    gap = 0.045
    top, top_c = face(c, ur, ul, gap, 1.0)
    left, left_c = face(c, ul, dn, gap, 1.0)
    right, right_c = face(c, ur, dn, gap, 1.0)

    def pips(coords, centres, r=0.12):
        return lambda x, y: any(
            (coords(x, y)[0] - a) ** 2 + (coords(x, y)[1] - b) ** 2 <= r * r
            for a, b in centres)

    return [
        (top, 1.0),
        (left, 0.82),
        (right, 0.62),
        (pips(top_c, [(0.52, 0.52)], 0.14), 0.0),
        (pips(left_c, [(0.32, 0.32), (0.74, 0.74)]), 0.0),
        (pips(right_c, [(0.27, 0.27), (0.52, 0.52), (0.77, 0.77)]), 0.0),
    ]


def icon_coins():
    rx, ry, h, pad = 0.19, 0.075, 0.075, 0.025
    layers = []

    def coin(cx, cy):
        layers.append((union(ellipse(cx, cy, rx + pad, ry + pad),
                             rect(cx - rx - pad, cy, cx + rx + pad, cy + h),
                             ellipse(cx, cy + h, rx + pad, ry + pad)), 0.0))
        layers.append((union(rect(cx - rx, cy, cx + rx, cy + h),
                             ellipse(cx, cy + h, rx, ry)), 0.68))
        layers.append((ellipse(cx, cy, rx, ry), 1.0))
        layers.append((ellipse(cx, cy, rx * 0.62, ry * 0.55), 0.84))

    # back stack (higher, right) first, then the front stack
    for k in range(4):
        coin(0.64, 0.66 - k * h)
    for k in range(3):
        coin(0.34, 0.80 - k * h)
    return layers


def icon_pass():
    def slash(x, y):
        dx, dy = x - 0.5, y - 0.5
        return abs(dx + dy) / math.sqrt(2) <= 0.05 and dx * dx + dy * dy <= 0.33 ** 2

    ring = lambda x, y: 0.30 ** 2 <= (x - 0.5) ** 2 + (y - 0.5) ** 2 <= 0.40 ** 2
    return [(union(ring, slash), 1.0)]


def icon_shield():
    top, mid, bot, w = 0.12, 0.48, 0.90, 0.33

    def width(y):
        if y < top:
            return -1
        if y <= mid:
            return w
        if y <= bot:
            t = (y - mid) / (bot - mid)
            return w * (1 - t) ** 0.75
        return -1

    whole = lambda x, y: abs(x - 0.5) <= width(y)
    right = lambda x, y: x > 0.5 and abs(x - 0.5) <= width(y)
    return [(whole, 1.0), (right, 0.74)]


def sword(theta, grow=0.0):
    dx, dy = math.cos(theta), math.sin(theta)

    def inside(x, y):
        px, py = x - 0.5, y - 0.5
        s = px * dx + py * dy          # along the blade (negative = tip)
        d = abs(-px * dy + py * dx)    # across the blade
        g = grow
        if -0.40 - g <= s <= 0.20 and d <= 0.048 + g:
            return True
        if -0.48 - g <= s < -0.40 and d <= (0.048 + g) * (s + 0.48 + g) / (0.08 + g):
            return True
        if 0.20 <= s <= 0.255 and d <= 0.14 + g:
            return True
        if 0.255 < s <= 0.40 and d <= 0.03 + g:
            return True
        return (s - 0.425) ** 2 + d * d <= (0.05 + g) ** 2

    return inside


def icon_swords():
    a, b = math.radians(45), math.radians(135)
    return [(sword(a), 1.0), (sword(b, 0.03), 0.0), (sword(b), 1.0)]


def icon_plus():
    return [(union(rect(0.38, 0.12, 0.62, 0.88), rect(0.12, 0.38, 0.88, 0.62)), 1.0)]


def sparkle(cx, cy, r):
    return lambda x, y: math.sqrt(abs(x - cx)) + math.sqrt(abs(y - cy)) <= math.sqrt(r)


def icon_wand():
    x0, y0, x1, y1 = 0.18, 0.84, 0.60, 0.42
    lx, ly = x1 - x0, y1 - y0
    length = math.hypot(lx, ly)

    def stick(x, y):
        t = ((x - x0) * lx + (y - y0) * ly) / (length * length)
        if not 0 <= t <= 1:
            return False
        return abs((x - x0) * ly - (y - y0) * lx) / length <= 0.045

    return [
        (stick, 0.8),
        (sparkle(0.68, 0.32, 0.24), 1.0),
        (sparkle(0.86, 0.58, 0.10), 1.0),
        (sparkle(0.42, 0.14, 0.09), 1.0),
    ]


def icon_crown():
    def body(x, y):
        if not 0.18 <= x <= 0.82 or y > 0.74:
            return False
        # three spikes: peaks at x=0.18, 0.5, 0.82; valleys at 0.34 / 0.66
        peaks = [(0.18, 0.26), (0.5, 0.20), (0.82, 0.26)]
        valleys = [(0.34, 0.50), (0.66, 0.50)]
        pts = [peaks[0], valleys[0], peaks[1], valleys[1], peaks[2]]
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            if ax <= x <= bx:
                return y >= ay + (by - ay) * (x - ax) / (bx - ax)
        return False

    return [
        (union(body, rect(0.18, 0.78, 0.82, 0.86)), 1.0),
        (circle(0.18, 0.24, 0.06), 1.0),
        (circle(0.5, 0.18, 0.06), 1.0),
        (circle(0.82, 0.24, 0.06), 1.0),
    ]


ICONS = {
    "circle": (icon_circle, 128),
    "dice": (icon_dice, 64),
    "coins": (icon_coins, 64),
    "pass": (icon_pass, 64),
    "role_tank": (icon_shield, 64),
    "role_melee": (icon_swords, 64),
    "role_healer": (icon_plus, 64),
    "role_caster": (icon_wand, 64),
    "crown": (icon_crown, 64),
}


# --------------------------------------------------------------------------
# Writers
# --------------------------------------------------------------------------

def write_tga(path, rgba, size):
    # Uncompressed true-colour, 32bpp, 8 alpha bits, bottom-left origin.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 8)
    out = bytearray()
    for j in range(size - 1, -1, -1):
        for i in range(size):
            o = (j * size + i) * 4
            r, g, b, a = rgba[o:o + 4]
            out += bytes((b, g, r, a))
    with open(path, "wb") as f:
        f.write(header + out)


def write_png(path, w, h, rgb_rows):
    raw = b"".join(b"\x00" + bytes(row) for row in rgb_rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def preview(path, rendered):
    """Contact sheet: each icon tinted over the colour it sits on in-game."""
    tiles = [
        ("dice", (47, 125, 50), (232, 245, 225)),
        ("coins", (168, 121, 42), (255, 226, 140)),
        ("pass", (58, 67, 80), (200, 208, 218)),
        ("role_tank", (18, 26, 36), (52, 140, 235)),
        ("role_melee", (18, 26, 36), (220, 60, 60)),
        ("role_healer", (18, 26, 36), (80, 205, 90)),
        ("role_caster", (18, 26, 36), (175, 110, 255)),
        ("crown", (18, 26, 36), (255, 205, 70)),
        ("circle", (18, 26, 36), (200, 208, 218)),
    ]
    cell, scale = 144, 2
    w, h = cell * len(tiles), cell
    rows = [[0] * (w * 3) for _ in range(h)]
    for t, (name, bg, fg) in enumerate(tiles):
        px, size = rendered[name]
        k = 64 * scale / size
        off = (cell - 64 * scale) // 2
        for y in range(cell):
            for x in range(cell):
                ix, iy = int((x - off) / k), int((y - off) / k)
                a = 0
                if 0 <= ix < size and 0 <= iy < size:
                    a = px[(iy * size + ix) * 4 + 3] / 255
                o = (t * cell + x) * 3
                for c in range(3):
                    rows[y][o + c] = round(bg[c] * (1 - a) + fg[c] * a)
    write_png(path, w, h, rows)


def main():
    os.makedirs(MEDIA, exist_ok=True)
    rendered = {}
    for name, (fn, size) in ICONS.items():
        px = render(fn(), size)
        rendered[name] = (px, size)
        write_tga(os.path.join(MEDIA, name + ".tga"), px, size)
        print("wrote media/%s.tga (%dx%d)" % (name, size, size))
    if "--preview" in sys.argv:
        out = sys.argv[sys.argv.index("--preview") + 1]
        preview(out, rendered)
        print("wrote", out)


if __name__ == "__main__":
    main()
