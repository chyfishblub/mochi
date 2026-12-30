"""Exports the final Mochi for the app: Resources/mochi.png, peek.png, flowers.png.
Run from the project folder: python design/export_sprites.py      (needs Pillow)
Row and column order must match Sources/Mochi/Sprites.swift."""
import os, sys
from PIL import Image
import mochi_pixels as mp
from mochi_pixels import Grid, ell, icon, rgb, INK, N, LO, TOP

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources")
POSES = [p for p, _ in mp.POSES]

def blit(img, g, ox, oy, dx=0, dy=0, w=99, h=99):
    for (x, y), c in g.p.items():
        if 0 <= x + dx < w and 0 <= y + dy < h: img.putpixel((ox + x + dx, oy + y + dy), c + (255,))

# body: one row per pose, two frames
body = Image.new("RGBA", (N * 2, N * len(POSES)))
for r, pose in enumerate(POSES):
    for f in (0, 1): blit(body, mp.draw("M", pose, f), f * N, r * N, -LO, -TOP, N, N)
body.save(f"{OUT}/mochi.png")

# face from the front, for peeking out of the notch
F = 24
def face(kind):
    s = mp.STYLES["M"]; g = Grid(); y0 = -1 if kind == "alert" else 0
    B, S, H = rgb(s["body"]), rgb(s["body_s"]), rgb(s["body_h"])
    g.shape(ell(11.5, 24, 10.5, 5), B, S)
    cells = g.shape(ell(11.5, 16 + y0, 8.3, 7.4), B)
    for (x, y) in cells:
        if (x, y + 1) not in cells: g.set(x, y, S)
    mp.flower_hat(g, 11, 10 + y0)
    look = {"left": -1, "right": 1}.get(kind, 0)
    for ex in (6, 15):
        x, y = ex + look, 15 + y0
        if kind in ("blink", "nap"):
            for a, b in ((-1, 1), (0, 2), (1, 2), (2, 1)): g.set(x + a, y + b, INK)
        else:
            for a in range(2):
                for b in range(3): g.set(x + a, y + b, INK)
            g.set(x + 1, y, (255, 255, 255))
    for x in (4, 5, 17, 18): g.set(x, 19 + y0, rgb(s["blush"]))
    for x in range(9, 15): g.set(x, 18 + y0, rgb(s["beak"]))
    for x in range(8, 16): g.set(x, 19 + y0, rgb(s["beak"]))
    for x in range(9, 15): g.set(x, 20 + y0, rgb(s["beak_s"]))
    g = g.outlined()
    if kind == "nap": icon(g, "zs", 20, 5, rgb("6EC6F5"))
    return g
FACES = ["open", "blink", "left", "right", "alert", "nap"]
peek = Image.new("RGBA", (F * len(FACES), F))
for i, k in enumerate(FACES): blit(peek, face(k), i * F, 0, 0, 0, F, F)
peek.save(f"{OUT}/peek.png")

# bubble icons: a flower coloured by source, with a glyph for what happened
GLYPHS = {"waiting": [".##.", "#..#", "..#.", "....", "..#."], "finished": ["....", "...#", "#.#.", ".#..", "...."],
          "failed": [".##.", ".##.", ".##.", "....", ".##."], "tab": ["....", ".##.", ".##.", "....", "...."],
          "event": [".#..", ".#..", ".##.", "....", "...."]}
SOURCES = {"claude": ("F6A184", "DB7455"), "chrome": ("8FC1F5", "5B93D6"), "grok": ("C9B8E4", "9A83C4"),
           "duet": ("FFD97A", "E5AE3F"), "calendar": ("A5D79A", "74B06C")}
I = 17
icons = Image.new("RGBA", (I * len(GLYPHS), I * len(SOURCES)))
for r, (c, cs) in enumerate(SOURCES.values()):
    for k, rows in enumerate(GLYPHS.values()):
        g = Grid()
        for px, py in ((8, 3.6), (12.6, 6.8), (11, 12.2), (5, 12.2), (3.4, 6.8)): g.shape(ell(px, py, 2.9, 2.9), rgb(c), rgb(cs))
        g.shape(ell(8, 8, 3.9, 3.9), rgb("FFF6D8"))
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch == "#": g.set(6 + i, 6 + j, INK)
        blit(icons, g.outlined(), k * I, r * I, 0, 0, I, I)
icons.save(f"{OUT}/flowers.png")

# misty meadow behind the bubbles; the app anchors it to the bottom of the panel
import math, random
MW, MH = 176, 130
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
def ramp(cols, t, x, y):
    t = max(0, min(.9999, t)) * (len(cols) - 1); i = int(t)
    return cols[i + (1 if t - i > (BAYER[y % 4][x % 4] + .5) / 16 else 0)]
random.seed(7)
sky = [rgb(c) for c in ("EEF1EE", "DFE9DD", "C9DBC3", "B3CDAA", "9DBF93")]
meadow = Image.new("RGBA", (MW, MH))
for y in range(MH):
    up = MH - 1 - y
    for x in range(MW):
        c = ramp(sky, 1 - (up - 8) / 34 + .10 * math.sin(x / 13), x, y)
        # soft far trees, taller on the left as in the photo
        tree = 17 + 13 * max(0, 1 - x / 70) + 3.0 * math.sin(x / 5.0) + 2.0 * math.sin(x / 2.3 + 1)
        if up < tree: c = ramp([rgb("A9C99E"), rgb("8DB681"), rgb("7BA870")], 1 - up / tree, x, y)
        hill = 7 + 1.6 * math.sin(x / 17 + 1)
        if up < hill: c = ramp([rgb("7FB26C"), rgb("6A9F59"), rgb("588B4B")], 1 - up / hill, x, y)
        meadow.putpixel((x, y), c + (255,))
def dot(x, up, c):
    if 0 <= x < MW: meadow.putpixel((x, MH - 1 - up), rgb(c) + (255,))
for _ in range(46):
    x = random.randrange(MW); h = random.choice((1, 2, 2, 3)); b = random.randrange(5, 8)
    for i in range(h): dot(x, b + i, "588B4B" if i == 0 else "8CC077")
for x in (6, 47, 63, 88, 109, 131, 148, 166):
    b = random.randrange(5, 8); petal = random.choice(("D9A6EA", "E7C2F3", "D9A6EA", "FFF3D6"))
    dot(x, b - 1, "4A7F3C"); dot(x, b, "4A7F3C")
    for a, d in ((-1, 2), (1, 2), (0, 3), (0, 1)): dot(x + a, b + d, petal)
    dot(x, b + 2, "FFD45E")
meadow.save(f"{OUT}/meadow.png")

if len(sys.argv) > 1:      # contact sheet for looking at
    s = mp.sheet("M", 0); s.save(f"{sys.argv[1]}/final.png")
    a, b = mp.sheet("M", 0), mp.sheet("M", 1)
    a.save(f"{sys.argv[1]}/final.gif", save_all=True, append_images=[b], duration=[420, 420], loop=0)
    big = Image.new("RGBA", (F * len(FACES) * 7, F * 7 + I * 3 * 6), (30, 30, 34, 255))
    p = peek.resize((peek.width * 7, peek.height * 7), 0); big.paste(p, (0, 0), p)
    q = icons.resize((icons.width * 6, icons.height * 6), 0); big.paste(q, (0, F * 7), q); big.save(f"{sys.argv[1]}/parts.png")
