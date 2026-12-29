"""Draws the pixel-art Mochi options and their action sheets.

Every pose is drawn on a 40x40 grid from simple shapes, shaded and outlined
automatically, so all poses of one design stay consistent.
Run:  python mochi_pixels.py <output folder>      (needs Pillow)
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont

N = 40            # frame size; shapes use coordinates LO..HI so effects have room
LO, HI = -4, 36
TOP = -7         # first row; the frame is N rows tall
INK = (27, 22, 38)

def rgb(h): return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

STYLES = {
    "A": dict(name="Butterbean", blurb="Round yellow duckling, coral beak",
        body="FFE066", body_s="F6B23C", body_h="FFF3B0", head=None, head_s=None, head_h=None,
        wing="FFD23F", wing_s="E8962E", beak="FF8A5B", beak_s="E85D4A", foot="F0703F",
        blush="FF9E8A", hr=(7.6, 7.0), br=(10.6, 7.6), hc=(18, 12), bc=(14.5, 20.5), tuft=True),
    "B": dict(name="Little Mallard", blurb="Green head, white collar, curly tail",
        body="8A6A5C", body_s="66493F", body_h="A5836F", head="3FAE4A", head_s="1F7A45", head_h="7ED957",
        wing="CFC6B8", wing_s="A2968C", beak="FFC145", beak_s="E8892B", foot="F0803A",
        blush=None, hr=(6.8, 6.6), br=(10.4, 7.0), hc=(19, 10.5), bc=(14.5, 21), tuft=False,
        collar="FFF6E0", tail="D9D0C4"),
    "C": dict(name="Sakura Mochi", blurb="Rice-cake duck with a leaf hat",
        body="FFE3E6", body_s="F3B4C2", body_h="FFF8F6", head=None, head_s=None, head_h=None,
        wing="FFD0D8", wing_s="E896AC", beak="FFB84D", beak_s="EE8A3A", foot="F59A4A",
        blush="FF8FA8", hr=(8.2, 7.0), br=(11.0, 7.6), hc=(17.5, 12.5), bc=(15, 20.5), tuft=False,
        leaf=("6CC04A", "3E8E41")),
}

# The chosen Mochi: Butterbean wearing an upside-down purple flower.
STYLES["M"] = dict(STYLES["A"], name="Mochi", blurb="Butterbean with a purple flower hat", tuft=False,
                   flower=("D9A6EA", "B078CF", "F1D0FA", "6FA84F", "4A7F3C"))

def flower_hat(g, cx, top):
    """Petals droop over the crown of the head, green sepal and stem on top."""
    p, ps, ph, gr, grd = (rgb(c) for c in STYLES["M"]["flower"])
    for row, half in ((-2, 3), (-1, 5), (0, 6), (1, 7)):
        for x in range(-half, half + 1): g.set(cx + x, top + row, p)
    for x in range(-7, 8):                       # scalloped, frilly rim
        if x % 4 != 1: g.set(cx + x, top + 2, ps)
        if x % 4 == 1: g.set(cx + x, top + 1, ps)
    for x in (-5, -1, 3): g.set(cx + x, top, ph); g.set(cx + x, top - 1, ph)
    for x in (-3, 1, 5): g.set(cx + x, top, ps)
    for x in range(-2, 3): g.set(cx + x, top - 3, gr)
    for x in range(-1, 2): g.set(cx + x, top - 4, gr)
    g.set(cx + 2, top - 3, grd); g.set(cx + 1, top - 4, grd)
    for i in range(4): g.set(cx + (1 if i > 2 else 0), top - 5 - i, grd)

class Grid:
    def __init__(s): s.p = {}
    def set(s, x, y, c):
        if LO <= x < HI and TOP <= y < TOP + N and c: s.p[(x, y)] = c
    def shape(s, inside, c, shade=None, hi=None, hi_at=None):
        """Fill where inside(x,y); lower-right rim gets shade, a small patch gets highlight."""
        cells = {(x, y) for x in range(LO, HI) for y in range(TOP, TOP + N) if inside(x, y)}
        for (x, y) in cells:
            col = c
            if shade and ((x + 2, y + 2) not in cells or (x + 1, y + 3) not in cells): col = shade
            if hi and hi_at and (x - hi_at[0]) ** 2 / 5.5 + (y - hi_at[1]) ** 2 / 2.2 <= 1: col = hi
            s.set(x, y, col)
        return cells
    def merge(s, other):
        s.p.update(other.p)
    def outlined(s):
        out = dict(s.p)
        for (x, y) in s.p:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                q = (x + dx, y + dy)
                if q not in s.p and LO <= q[0] < HI and TOP <= q[1] < TOP + N: out[q] = INK
        g = Grid(); g.p = out; return g

def ell(cx, cy, rx, ry, rot=0.0):
    ca, sa = math.cos(rot), math.sin(rot)
    def f(x, y):
        dx, dy = x - cx, y - cy
        u, v = dx * ca + dy * sa, -dx * sa + dy * ca
        return (u / rx) ** 2 + (v / ry) ** 2 <= 1
    return f

ICONS = {
    "bang": ["##", "##", "##", "##", "..", "##"],
    "heart": [".#.#.", "#####", "#####", ".###.", "..#.."],
    "z": ["####", "..#.", ".#..", "####"],
    "zs": ["###", ".#.", "###"],
    "drop": ["..#..", ".###.", "#####", "#####", ".###."],
    "star": ["..#..", ".###.", "#####", ".###.", ".#.#."],
    "check": ["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."],
}
def icon(g, name, x, y, c):
    for j, row in enumerate(ICONS[name]):
        for i, ch in enumerate(row):
            if ch == "#": g.set(x + i, y + j, c)

def draw(style, pose, frame=0):
    """One frame of one pose. frame is 0 or 1 (every pose is a 2-frame loop)."""
    st = {k: (rgb(v) if isinstance(v, str) and len(v) == 6 and k not in ("name", "blurb") else v) for k, v in STYLES[style].items()}
    up = 0; squash = 0; head_dx = head_dy = 0
    eye = "open"; beak = "shut"; wing = "rest"; feet = "stand"; tilt = 0
    if pose == "idle": squash = frame
    elif pose == "blink": eye = "shut" if frame == 0 else "open"
    elif pose == "alert": up = 1 - frame; head_dy = -1; eye = "wide"
    elif pose == "quack": beak = "open" if frame == 0 else "shut"; head_dy = -1 if frame == 0 else 0
    elif pose == "flap": up = 3 if frame == 0 else 0; wing = "up" if frame == 0 else "down"; beak = "open" if frame == 0 else "shut"; feet = "air" if frame == 0 else "stand"; eye = "wide"
    elif pose == "walk": feet = "step1" if frame == 0 else "step2"; head_dx = 1 - frame; up = frame
    elif pose == "deliver": beak = "letter"; up = frame; eye = "happy"
    elif pose == "happy": eye = "happy"; up = 1 if frame == 0 else 0; wing = "half" if frame == 0 else "rest"
    elif pose == "sleep": eye = "shut"; head_dy = 3; head_dx = -1; feet = "none"; squash = frame
    elif pose == "worry": eye = "worry"; head_dx = frame
    elif pose == "done": eye = "happy"; wing = "up"; up = frame
    elif pose == "bath": feet = "none"; eye = "happy" if frame else "open"

    dy = 2 if feet == "none" else 0
    g = Grid()
    bx, by = st["bc"][0], st["bc"][1] - up + dy
    hx, hy = st["hc"][0] + head_dx, st["hc"][1] - up + head_dy + dy + (squash * 1)
    brx, bry = st["br"]

    # feet
    foot_y = 30 if feet != "air" else 30 - up + 1
    for i, fx in enumerate((12, 17)):
        if feet == "none": break
        ox = oy = 0
        if feet == "step1": ox, oy = ((-2, 0), (2, -1))[i]
        if feet == "step2": ox, oy = ((1, -1), (-1, 0))[i]
        for x in range(4): g.set(fx + x + ox, foot_y + oy, st["foot"])
        for y in range(2): g.set(fx + 1 + ox, foot_y - 1 - y + oy, st["foot"])

    # tail
    if style == "B":
        g.shape(ell(3.6, by - 4.5, 3.6, 2.2, 0.75), st["tail"], st["wing_s"])
        g.set(2, int(by - 8), INK); g.set(3, int(by - 9), INK)
    else:
        g.shape(ell(bx - brx + 1.0, by - 3.6, 3.2, 2.3, 0.7), st["body"], st["body_s"])

    # body, flat-bottomed so it sits like a mochi
    base = by + bry - 1.0
    def body(x, y):
        return y <= base and ((x - bx) / brx) ** 2 + ((y - by) / (bry + 0.3)) ** 2 <= 1
    g.shape(body, st["body"], st["body_s"])
    if style == "B":   # paler belly
        g.shape(lambda x, y: body(x, y) and y > by + 3.2 and x < bx + 5, rgb("D8CDBD"), st["wing_s"])

    # head
    hrx, hry = st["hr"]
    hc, hs, hh = (st["head"], st["head_s"], st["head_h"]) if st["head"] else (st["body"], None, st["body_h"])
    if st.get("collar"):
        g.shape(lambda x, y: ell(hx - 0.8, hy + hry - 0.2, 5.4, 2.0)(x, y), st["collar"])
    g.shape(ell(hx, hy, hrx, hry), hc, hs, None if st.get("flower") else hh, (hx - 2.5, hy - 3.6))
    if style != "B":   # soft shade under the chin so head and body read as two shapes
        for x in range(LO, HI):
            for y in range(TOP, TOP + N):
                if ell(hx, hy, hrx, hry)(x, y) and not ell(hx, hy - 1.3, hrx + 0.6, hry)(x, y) and x < hx + 3:
                    g.set(x, y, st["body_s"])
    if st.get("tuft"):
        t = int(hy - hry)
        for x, y in ((0, 0), (0, -1), (-1, -2), (-2, -2), (1, -1), (2, -2)): g.set(int(hx) + x - 1, t + y, st["body"])
    if st.get("leaf"):
        l, ld = rgb(st["leaf"][0]), rgb(st["leaf"][1])
        t = hy - hry + 0.4
        g.shape(ell(hx - 1.5, t, 5.2, 1.9, -0.18), l, ld)
        for i in range(-3, 4): g.set(int(hx - 1.5 + i), int(round(t - i * 0.18)), ld)
        g.set(int(hx + 3), int(t - 2), ld); g.set(int(hx + 4), int(t - 3), ld)

    if st.get("flower"): flower_hat(g, int(round(hx)) - 1, int(round(hy - hry)))

    # beak
    kx, ky = int(round(hx + hrx - 1.5)), int(round(hy + 0.5))
    B, BS = st["beak"], st["beak_s"]
    if beak == "open":
        for x in range(6): g.set(kx + x, ky - 2, B)
        for x in range(5): g.set(kx + x, ky - 1, B)
        for x in range(2): g.set(kx + x, ky, rgb("A8324A"))
        for x in range(2): g.set(kx + x, ky + 1, rgb("A8324A"))
        for x in range(5): g.set(kx + x, ky + 2, BS)
    else:
        for x in range(5): g.set(kx + x, ky - 1, B)
        for x in range(6): g.set(kx + x, ky, B)
        for x in range(5): g.set(kx + x, ky + 1, BS)

    # wing
    wx, wy = bx - 2.6, by + 0.6
    W, WS = st["wing"], st["wing_s"]
    def wing_shape(f):
        cells = g.shape(f, W)
        for (x, y) in cells:      # thin darker edge so the wing reads against the body
            if any((x + a, y + b) not in cells for a, b in ((-1, 0), (0, 1), (1, 1))): g.set(x, y, WS)
    if wing == "rest": wing_shape(ell(wx, wy, 5.4, 3.3, -0.12))
    elif wing == "half": wing_shape(ell(wx - 1.6, wy - 1.6, 5.4, 3.0, 0.45))
    elif wing == "up": wing_shape(ell(wx - 2.8, wy - 5.2, 6.4, 2.9, 1.05))
    elif wing == "down": wing_shape(ell(wx - 0.5, wy + 1.6, 5.8, 3.0, -0.5))

    # face
    ex, ey = int(round(hx + 2.4)), int(round(hy - 1.6))
    if eye in ("open", "wide", "worry"):
        h = 4 if eye == "wide" else 3
        for y in range(h):
            for x in range(2): g.set(ex + x, ey + y - (1 if eye == "wide" else 0), INK)
        g.set(ex + 1, ey - (1 if eye == "wide" else 0), (255, 255, 255))
        if eye == "worry":
            g.set(ex - 1, ey - 2, INK); g.set(ex, ey - 3, INK); g.set(ex + 1, ey - 3, INK)
    elif eye == "shut":
        for x, y in ((-1, 1), (0, 2), (1, 2), (2, 1)): g.set(ex + x, ey + y, INK)
    elif eye == "happy":
        for x, y in ((-1, 2), (0, 1), (1, 1), (2, 2)): g.set(ex + x, ey + y, INK)
    if st["blush"]:
        for x in range(3): g.set(ex - 2 + x, ey + 4, st["blush"])
        g.set(ex - 1, ey + 5, st["blush"])

    if beak == "letter":
        lx, ly = kx + 1, ky + 1
        for x in range(8):
            for y in range(6): g.set(lx + x - 1, ly + y, (255, 252, 240))
        for i in range(4): g.set(lx - 1 + i, ly + i, rgb("C9B8A8")); g.set(lx + 6 - i, ly + i, rgb("C9B8A8"))
        g.set(lx + 2, ly + 3, rgb("E85D4A")); g.set(lx + 3, ly + 3, rgb("E85D4A"))

    g = g.outlined()

    # water covers the bottom of the bath pose
    if pose == "bath":
        for y in range(26, 31):
            for x in range(LO, HI):
                half = 18 - abs(y - 28) * 2
                if abs(x - 15.5) <= half: g.set(x, y, rgb("8FD3F4") if (x + frame * 2 + y) % 7 < 5 else rgb("D8F3FF"))

    # little effects, on top and without outline
    red, blue, pink, gold = rgb("FF5A5F"), rgb("6EC6F5"), rgb("FF7A9C"), rgb("FFC93C")
    if pose == "alert": icon(g, "bang", 31, -2 + frame, red)
    if pose == "quack" and frame == 0:
        for x, y in ((32, 7), (33, 6), (33, 11), (34, 11), (32, 15), (33, 16)): g.set(x, y, rgb("FFFFFF"))
    if pose == "flap":
        for x, y in ((-1, 7), (-2, 6), (32, 2), (33, 1), (0, 27), (-1, 28), (29, 28), (30, 29)):
            if frame == 0: g.set(x, y, gold)
    if pose == "happy": icon(g, "heart", 29, -1 + frame, pink); icon(g, "heart", 0, 3 - frame, pink)
    if pose == "sleep": icon(g, "z", 28, 4 - frame, blue); icon(g, "zs", 32, -1 + frame, blue)
    if pose == "worry": icon(g, "drop", 2, 3 + frame, blue)
    if pose == "done": icon(g, "check", 28, -2 + frame, rgb("58C46B"))
    return g

def peek(style, frame=0, eye="open"):
    """Mochi's head only, for poking up in the collapsed notch."""
    g = draw(style, "blink" if eye == "shut" else "idle", 0)
    top = int(STYLES[style]["hc"][1] + STYLES[style]["hr"][1] - 1)
    q = Grid(); q.p = {k: v for k, v in g.p.items() if k[1] <= top and k[0] >= 8}
    return q

POSES = [("idle", "Hanging out"), ("blink", "Blink"), ("walk", "Waddle in"), ("alert", "Needs you!"),
         ("quack", "Quack"), ("flap", "Nagging"), ("deliver", "Bring a message"), ("happy", "You clicked!"),
         ("done", "Task finished"), ("worry", "Something broke"), ("sleep", "Snoozed"), ("bath", "All clear")]

def paste(img, g, ox, oy, k):
    d = ImageDraw.Draw(img)
    for (x, y), c in g.p.items():
        d.rectangle([ox + (x - LO) * k, oy + (y - TOP) * k, ox + (x - LO) * k + k - 1, oy + (y - TOP) * k + k - 1], fill=c)

def font(sz, bold=True):
    return ImageFont.truetype("/System/Library/Fonts/Supplemental/ChalkboardSE.ttc", sz, index=2 if bold else 0)

def sheet(style, frame=0):
    st = STYLES[style]; k = 6; cell = N * k; pad = 26; lab = 40
    W = pad * 5 + cell * 4; top = 116; strip = 300
    H = top + 3 * (cell + lab + pad) + strip
    img = Image.new("RGB", (W, H), rgb("E9E6E1")); d = ImageDraw.Draw(img)
    d.text((pad, 18), f"{style}. {st['name']}", font=font(44), fill=INK)
    d.text((pad, 72), st["blurb"], font=font(22, False), fill=(110, 102, 110))
    for i, (p, label) in enumerate(POSES):
        x = pad + (i % 4) * (cell + pad); y = top + (i // 4) * (cell + lab + pad)
        d.rectangle([x, y, x + cell - 1, y + cell - 1], fill=rgb("CFD6DB"))
        paste(img, draw(style, p, frame), x, y, k)
        d.text((x + cell / 2, y + cell + 6), label, font=font(21), fill=INK, anchor="ma")
    # in the notch, shown at twice real size
    y = H - strip; d.rectangle([0, y, W, H], fill=rgb("8FB0C8"))
    d.text((pad, y + 74), "Peeking", font=font(19), fill=INK)
    d.rounded_rectangle([pad, y - 20, pad + 300, y + 64], 20, fill=(0, 0, 0)); d.rectangle([0, y - 20, W, y - 1], fill=rgb("E9E6E1"))
    paste(img, peek(style, frame), pad + 216, y + 64 - (int(st["hc"][1] + st["hr"][1] - 1) - TOP + 1) * 2, 2)
    ox = pad + 340; ow = W - ox - pad
    d.rounded_rectangle([ox, y - 30, ox + ow, y + 236], 40, fill=(0, 0, 0)); d.rectangle([0, y - 30, W, y - 1], fill=rgb("E9E6E1"))
    paste(img, draw(style, "deliver", frame), ox + 4, y + 24, 5)
    bx = ox + 212
    d.rounded_rectangle([bx, y + 82, ox + ow - 22, y + 188], 14, fill=rgb("FFF7E3"))
    d.text((bx + 20, y + 98), "Claude needs you", font=font(26), fill=INK)
    d.text((bx + 20, y + 138), "Landing page", font=font(20, False), fill=(120, 105, 100))
    return img

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    for s in "ABC":
        a, b = sheet(s, 0), sheet(s, 1)
        a.save(f"{out}/option-{s}.png")
        a.save(f"{out}/option-{s}.gif", save_all=True, append_images=[b], duration=[420, 420], loop=0)
