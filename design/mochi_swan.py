"""Mini-swan Mochi options, on the same grid and action sheet as mochi_pixels.py.
Run: python mochi_swan.py <output folder>      (needs Pillow)"""
import math, os, sys
import mochi_pixels as mp
from mochi_pixels import Grid, ell, icon, rgb, INK, LO, HI, TOP, N

SWANS = {
    "A": dict(name="Snowbell", blurb="Classic white mini swan",
        body="FFFFFF", body_s="C9D6EA", wing="F1F5FC", wing_s="A9BAD6", beak="FF9A3C", beak_s="E5702A",
        mask="1B1626", foot="F0803A", blush="FFB3BC", crown=None, fluff=False),
    "B": dict(name="Pebble", blurb="Fluffy grey baby swan (a cygnet)",
        body="CFCBD3", body_s="A19BAA", wing="BDB7C4", wing_s="857E92", beak="8E7F96", beak_s="6A5C75",
        mask=None, foot="7D7088", blush="F2A7B0", crown=None, fluff=True),
    "C": dict(name="Peony", blurb="Blush pink swan with a tiny crown",
        body="FFE4EA", body_s="F2B0C3", wing="FFD0DB", wing_s="E48FAA", beak="FFB03A", beak_s="EC7F2E",
        mask="6A2C48", foot="F59A4A", blush="FF8FA8", crown="FFC93C", fluff=False),
}

def bez(pts, n=40):
    """Smooth curve through control points (Catmull-Rom)."""
    p = [pts[0]] + list(pts) + [pts[-1]]; out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(n):
            t = k / n
            out.append(tuple(.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t
                       + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    return out + [pts[-1]]

def draw(style, pose, frame=0):
    s = SWANS[style]; c = {k: rgb(v) if isinstance(v, str) and k not in ("name", "blurb") else v for k, v in s.items()}
    baby = c["fluff"]
    f0 = frame == 0
    up = dx = dy = sink = 0; eye = "open"; beak = "shut"; wing = "rest"; feet = "stand"
    if pose == "idle": dy = frame
    elif pose == "blink": eye = "shut" if f0 else "open"
    elif pose == "walk": feet = "a" if f0 else "b"; dx = 1 - frame; up = frame
    elif pose == "alert": dy = -2 + frame; eye = "wide"
    elif pose == "quack": beak = "open" if f0 else "shut"; dx = 1 if f0 else 0; dy = 0 if f0 else 1
    elif pose == "flap": up = 3 if f0 else 0; wing = "up" if f0 else "low"; eye = "wide"; beak = "open" if f0 else "shut"
    elif pose == "deliver": beak = "letter"; eye = "happy"; up = frame
    elif pose == "happy": eye = "happy"; up = 1 - frame; wing = "half" if f0 else "rest"
    elif pose == "done": eye = "happy"; wing = "up"; up = frame
    elif pose == "worry": eye = "worry"; dx = frame - 1; dy = 1
    elif pose == "sleep": eye = "shut"; feet = "none"; sink = 2; dy = frame
    elif pose == "bath": feet = "none"; sink = 2; eye = "happy" if frame else "open"; dy = frame

    g = Grid()
    bx, by = 12.5, 22.5 - up + sink
    # head position, then a neck that always joins it to the chest
    hx, hy = (21, 11) if baby else (22.0, 4.5)
    hx += dx; hy += dy - up + sink
    if pose == "sleep": hx, hy = 18.5, 15.5 + dy
    if pose == "sleep": neck = [(19, by), (23, by - 3), (22, by - 7.5), (hx, hy)]
    elif baby: neck = [(17.5, by), (20.5, by - 5), (20, hy + 4), (hx, hy)]
    else: neck = [(17.5, by + 1), (22.6, by - 4), (18.6, (hy + by) / 2 - 2.2), (hx - 1.2, hy - .5)]
    nr = 3.0 if baby else 1.95
    curve = bez(neck)

    # feet
    fy = 30 - (up - 1 if up > 2 else 0)
    for i, fx in enumerate((10, 15)):
        if feet == "none": break
        ox = {"a": (-2, 2), "b": (1, -1)}.get(feet, (0, 0))[i]; oy = -1 if (feet == "a" and i) or (feet == "b" and not i) else 0
        for x in range(4): g.set(fx + ox + x, fy + oy, c["foot"])
        for y in range(3): g.set(fx + ox + 1, fy + oy - 1 - y, c["foot"])

    # upturned tail, body
    g.shape(ell(3.2, by - 3.6, 3.8, 2.0, .8), c["body"], c["body_s"])
    base = by + 5.4
    g.shape(lambda x, y: y <= base and ((x - bx) / (9.6 if baby else 10.2)) ** 2 + ((y - by) / 6.4) ** 2 <= 1, c["body"], c["body_s"])
    if pose == "sleep":   # tucked neck rests on the chest: fill the hollow
        g.shape(ell(19.5, by - 3.5, 4.2, 4.6), c["body"])
    # neck, shaded along its back, with a soft edge where it overlaps the body
    def on_neck(x, y, r): return any((x - a) ** 2 + (y - b) ** 2 <= r * r for a, b in curve)
    cells = {(x, y) for x in range(LO, HI) for y in range(TOP, TOP + N) if on_neck(x, y, nr)}
    for (x, y) in cells: g.set(x, y, c["body"])
    for (x, y) in cells:
        if (x - 1, y) not in cells and y > hy + 2: g.set(x, y, c["body_s"])
    # wing: folded, with two feather notches
    def wing_shape(f):
        w = g.shape(f, c["wing"])
        for (x, y) in w:
            if any((x + a, y + b) not in w for a, b in ((-1, 0), (0, 1), (1, 1))): g.set(x, y, c["wing_s"])
    if wing == "rest":
        if baby: wing_shape(ell(9.5, by - .4, 6.4, 3.8, .15))
        else:   # arched up over the back, the classic swan silhouette
            wing_shape(lambda x, y: ell(8.8, by - 3.2, 7.4, 5.0, .38)(x, y) or ell(4.6, by - 6.2, 3.6, 2.6, .8)(x, y))
            for x, y in ((3, -5), (4, -4), (5, -4), (6, -2), (7, -1), (8, -1), (10, -1), (11, 0), (12, 0)): g.set(x, int(by) + y, c["wing_s"])
    elif wing == "half": wing_shape(ell(8.0, by - 3, 7.6, 3.8, .55))
    elif wing == "up":
        wing_shape(ell(7.0, by - 7, 8.6, 3.6, 1.12))
        for y in (0, 3, 6): g.set(4 + y // 3, int(by - 10 + y), c["wing_s"]); g.set(5 + y // 3, int(by - 10 + y), c["wing_s"])
    else: wing_shape(ell(9.0, by + 1.6, 8.2, 3.6, -.25))

    # head
    hr = (5.8, 5.2) if baby else (4.5, 4.1)
    g.shape(ell(hx, hy, *hr), c["body"], c["body_s"] if baby else None)
    if baby:
        t = int(hy - hr[1])
        for x, y in ((-1, 0), (0, 0), (-1, -1), (1, -1)): g.set(int(hx) + x, t + y, c["body"])
    if c["crown"]:
        t = int(round(hy - hr[1])); x0 = int(hx) - 2
        for x in range(5): g.set(x0 + x, t, c["crown"])
        for x in (0, 2, 4): g.set(x0 + x, t - 1, c["crown"]); 
        g.set(x0 + 2, t - 2, c["crown"]); g.set(x0 + 2, t, rgb("FF5A7A"))

    # beak with the swan's dark mask at its base
    kx, ky = int(round(hx + hr[0] - .6)), int(round(hy + .6)); B, BS = c["beak"], c["beak_s"]
    if beak == "open":
        for x in range(5): g.set(kx + x, ky - 1, B)
        for x in range(2): g.set(kx + x, ky, rgb("A8324A")); 
        for x in range(4): g.set(kx + x, ky + 1, BS)
    else:
        L = 3 if baby else 4     # tips slightly downward
        for x in range(L - 1): g.set(kx + x, ky - 1, B)
        for x in range(L + 1): g.set(kx + x, ky, B)
        for x in range(1, L + 1): g.set(kx + x, ky + 1, BS)
    if c["mask"]:
        for x, y in ((0, -2), (0, -1), (-1, -1), (-1, 0), (1, -2)): g.set(kx + x, ky + y, c["mask"])

    # face
    ex, ey = int(round(hx + (.6 if baby else 0))), int(round(hy - 1.4))
    if eye in ("open", "worry", "wide"):
        top = ey - (1 if eye == "wide" else 0)
        for y in range(top, ey + 3):
            for x in range(2): g.set(ex + x, y, INK)
        g.set(ex + 1, top, (255, 255, 255))
        if eye == "worry": g.set(ex - 1, ey - 1, INK); g.set(ex, ey - 2, INK)
    elif eye == "shut":
        for x, y in ((-1, 1), (0, 2), (1, 2), (2, 1)): g.set(ex + x, ey + y, INK)
    else:
        for x, y in ((-1, 2), (0, 1), (1, 1), (2, 2)): g.set(ex + x, ey + y, INK)
    for x in range(2): g.set(ex - 2 + x, ey + 3, c["blush"])

    if beak == "letter":
        lx, ly = kx, ky + 1
        for x in range(8):
            for y in range(6): g.set(lx + x, ly + y, (255, 252, 240))
        for i in range(4): g.set(lx + i, ly + i, rgb("C9B8A8")); g.set(lx + 7 - i, ly + i, rgb("C9B8A8"))
        g.set(lx + 3, ly + 3, rgb("E85D4A")); g.set(lx + 4, ly + 3, rgb("E85D4A"))

    g = g.outlined()
    if pose == "bath":
        for y in range(27, 32):
            for x in range(LO, HI):
                if abs(x - 14) <= 18 - abs(y - 29) * 2:
                    g.set(x, y, rgb("8FD3F4") if (x + frame * 2 + y) % 7 < 5 else rgb("D8F3FF"))

    red, blue, pink, gold = rgb("FF5A5F"), rgb("6EC6F5"), rgb("FF7A9C"), rgb("FFC93C")
    if pose == "alert": icon(g, "bang", 31, -5 + frame, red)
    if pose == "quack" and f0:
        o = int(hy) - 7
        for x, y in ((33, 4), (34, 3), (34, 8), (35, 8), (33, 12), (34, 13)): g.set(x, y + o, (255, 255, 255))
    if pose == "flap" and f0:
        for x, y in ((-2, 4), (-3, 3), (33, 0), (34, -1), (-1, 28), (-2, 29), (27, 28), (28, 29)): g.set(x, y, gold)
    if pose == "happy": icon(g, "heart", 30, -5 + frame, pink); icon(g, "heart", 5, 3 - frame, pink)
    if pose == "done": icon(g, "check", 28, -4 + frame, rgb("58C46B"))
    if pose == "worry": icon(g, "drop", 8, 1 + frame, blue)
    if pose == "sleep": icon(g, "z", 27, 8 - frame, blue); icon(g, "zs", 32, 3 + frame, blue)
    return g

def peek(style, frame=0, eye="open"):
    """Head and a bit of neck, periscoping up inside the collapsed notch."""
    g = draw(style, "blink" if eye == "shut" else "idle", 0)
    q = Grid(); q.p = {k: v for k, v in g.p.items() if 13 <= k[0] <= 31 and k[1] <= (17 if SWANS[style]["fluff"] else PEEK_ROW)}
    return q
PEEK_ROW = 12

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."; os.makedirs(out, exist_ok=True)
    for s in SWANS.values(): s["hc"], s["hr"] = (22, 17 if s["fluff"] else PEEK_ROW), (0, 1)   # where the sheet clips the peek
    mp.STYLES, mp.draw, mp.peek = SWANS, draw, peek
    for k in SWANS:
        a, b = mp.sheet(k, 0), mp.sheet(k, 1)
        a.save(f"{out}/swan-{k}.png")
        a.save(f"{out}/swan-{k}.gif", save_all=True, append_images=[b], duration=[420, 420], loop=0)
